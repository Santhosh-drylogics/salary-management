# frozen_string_literal: true

# Read-only figures for the dashboard. Every number comes from the viewer's
# policy scopes, so a scoped user only sees their own employees; sections the
# viewer has no permission for are left out.
class DashboardOverview
  STATUTORY_CODES = %w[PF_EE PF_ER ESI_EE ESI_ER PT TDS].freeze

  def initialize(user, today: Date.current)
    @user = user
    @today = today
  end

  def as_json(*)
    body = { today:, headcount: active_employees.count, by_department:, by_country:, employees: employee_summary }
    body[:payroll] = annual_ctc if can?("salaries.read")
    body[:pending_approvals] = pending_compensations.count if can?("salaries.approve")
    if can?("payroll.read")
      body[:latest_run] = latest_run_summary # kept for older clients
      body[:pay_run] = pay_run
      body[:cost_trend] = cost_trend
    end
    body[:todos] = todos
    body
  end

  private

  attr_reader :user, :today

  def can?(key) = user.permission?(key)
  def scoped(model) = Pundit.policy_scope!(user, model)
  def financial_year = India.financial_year(today)

  def employees = scoped(Employee)
  def active_employees = employees.where(active: true)

  def by_department
    active_employees.joins(:department).group("departments.name").order("departments.name").count
  end

  def by_country = active_employees.group(:country_code).order(:country_code).count

  def employee_summary
    month = today.beginning_of_month..today.end_of_month
    {
      active: active_employees.count,
      india: active_employees.india.count,
      joined_this_month: active_employees.where(date_of_joining: month).count,
      leaving_this_month: active_employees.where(date_of_leaving: month).count,
      missing_statutory_details: missing_statutory.count
    }
  end

  # India employees payroll can't handle properly without these.
  def missing_statutory
    active_employees.india.where("work_state IS NULL OR uan IS NULL OR pan IS NULL OR bank_account_number IS NULL " \
                                 "OR date_of_joining IS NULL")
  end

  # Latest approved annual CTC per employee, summed by currency.
  def annual_ctc
    latest = scoped(Compensation).approved.where(employee_id: active_employees.select(:id))
      .where(effective_from: ..today)
      .select("DISTINCT ON (compensations.employee_id) compensations.*")
      .order("compensations.employee_id, compensations.effective_from DESC, compensations.id DESC")
    Compensation.from(latest, :compensations).group(:currency).order(:currency).sum(:annual_ctc).transform_values(&:to_s)
  end

  def pending_compensations
    scoped(Compensation).pending.where.not(created_by_id: user.id)
  end

  def runs = scoped(PayrollRun)
  def latest_run = @latest_run ||= runs.includes(:statutory_rule_set).order(period: :desc).first

  def latest_run_summary
    latest_run && { id: latest_run.id, label: latest_run.label, status: latest_run.status, needs_recompute: latest_run.needs_recompute }
  end

  # The run to act on now, with totals for the viewer's own employees.
  def pay_run
    run = latest_run
    next_period = next_run_period
    return { run: nil, next_period: } unless run

    entries = scoped(PayrollEntry).where(payroll_run: run)
    ok = entries.where(status: "ok")
    policy = PayrollRunPolicy.new(user, run)
    {
      run: {
        id: run.id, label: run.label, period: run.period, status: run.status, needs_recompute: run.needs_recompute,
        pay_date: run.period_end, unverified: run.statutory_rule_set.unverified?, progress: run.progress,
        can: { compute: policy.compute?, approve: policy.approve? }
      },
      totals: {
        employees: ok.count, errors: entries.where(status: "error").count,
        gross: ok.sum(:gross).to_s, deductions: ok.sum(:total_deductions).to_s,
        net_pay: ok.sum(:net_pay).to_s, employer_cost: ok.sum(:employer_cost).to_s
      },
      next_period:
    }
  end

  # The month HR can create next (only when the latest run is approved), for users who prepare payroll.
  def next_run_period
    return nil unless PayrollRunPolicy.new(user, PayrollRun).create?
    return today.beginning_of_month unless latest_run
    return nil unless latest_run.approved?

    latest_run.period.next_month
  end

  # One row per month of the current FY: the payroll cost split into what employees take home, taxes,
  # employee statutory contributions, other deductions and employer contributions (scoped, ok entries only).
  def cost_trend
    fy_start = India.fy_start(financial_year)
    months = (0..11).map { |i| fy_start >> i }
    fy_runs = runs.where(period: months.first..months.last).index_by(&:period)
    entries = scoped(PayrollEntry).where(status: "ok").joins(:payroll_run)
                                  .where(payroll_runs: { period: months.first..months.last })
    totals = entries.group("payroll_runs.period")
                    .pluck(Arel.sql("payroll_runs.period, COUNT(*), SUM(payroll_entries.gross), SUM(payroll_entries.total_deductions), " \
                                    "SUM(payroll_entries.net_pay), SUM(payroll_entries.employer_cost)"))
                    .to_h { |period, *values| [ period, values ] }
    codes = PayrollLineItem.joins(payroll_entry: :payroll_run).where(payroll_entry_id: entries.select(:id))
                           .where(component_code: STATUTORY_CODES)
                           .group("payroll_runs.period", :component_code).sum(:amount)

    {
      financial_year:,
      months: months.map do |month|
        run = fy_runs[month]
        count, gross, deductions, net, cost = totals[month]
        code = ->(c) { codes.fetch([ month, c ], 0) }
        row = { period: month, label: month.strftime("%b"), run_id: run&.id, status: run&.status }
        next row.merge(employees: 0) unless count

        tax = code.("TDS") + code.("PT")
        statutory = code.("PF_EE") + code.("ESI_EE")
        row.merge(
          employees: count, gross: gross.to_s, net_pay: net.to_s, employer_cost: cost.to_s,
          taxes: tax.to_s, employee_statutory: statutory.to_s, other_deductions: (deductions - tax - statutory).to_s,
          employer_contributions: (cost - gross).to_s,
          statutory: STATUTORY_CODES.to_h { |c| [ c, code.(c).to_s ] }
        )
      end
    }
  end

  def todos
    list = []
    if can?("salaries.approve")
      pending = pending_compensations.includes(:employee).order(:effective_from)
      add(list, "compensations", "Salary revisions waiting for your approval", pending.count, "warning",
          pending.limit(5).map { |c| { label: "#{c.employee.full_name} · from #{c.effective_from.strftime('%-d %b %Y')}", link: "/employees/#{c.employee_id}?tab=compensation" } })
    end
    if can?("payroll.approve")
      awaiting = runs.where(status: "computed").order(:period).select { |r| PayrollRunPolicy.new(user, r).approve? }
      add(list, "approve_runs", "Payroll runs waiting for your approval", awaiting.size, "warning",
          awaiting.map { |r| { label: r.label, link: "/payroll/#{r.id}" } })
    end
    if PayrollRunPolicy.new(user, PayrollRun).create? && latest_run
      if latest_run.needs_recompute || latest_run.failed?
        add(list, "recompute", "#{latest_run.label} needs to be computed again", 1, "error",
            [ { label: latest_run.label, link: "/payroll/#{latest_run.id}" } ])
      end
      errors = latest_run.payroll_entries.where(status: "error").count
      add(list, "entry_errors", "Employees with calculation errors in #{latest_run.label}", errors, "error",
          [ { label: "Review errors", link: "/payroll/#{latest_run.id}" } ])
    end
    if can?("employees.update")
      missing = missing_statutory.order(:employee_code)
      add(list, "statutory_details", "India employees missing PAN, UAN, bank, state or joining date", missing.count, "info",
          missing.limit(5).map { |e| { label: "#{e.full_name} (#{e.employee_code})", link: "/employees/#{e.id}?tab=statutory" } })
    end
    if can?("salaries.create")
      without = active_employees.where.not(id: scoped(Compensation).approved.select(:employee_id)).order(:employee_code)
      add(list, "no_compensation", "Active employees without an approved salary", without.count, "info",
          without.limit(5).map { |e| { label: "#{e.full_name} (#{e.employee_code})", link: "/employees/#{e.id}?tab=compensation" } })
    end
    if can?("tax_declarations.manage")
      undeclared = active_employees.india.where(tax_regime: "old")
                                   .where.not(id: TaxDeclaration.where(financial_year:).select(:employee_id)).order(:employee_code)
      add(list, "declarations", "Old-regime employees without FY #{financial_year} tax declarations", undeclared.count, "info",
          undeclared.limit(5).map { |e| { label: "#{e.full_name} (#{e.employee_code})", link: "/employees/#{e.id}?tab=tax" } })
    end
    if can?("statutory_settings.manage")
      rule_set = StatutoryRuleSet.active.find_by(country_code: "IN", financial_year:)
      if rule_set.nil?
        add(list, "rule_set_missing", "No active statutory rule set for FY #{financial_year}", 1, "error", [ { label: "Statutory rules", link: "/statutory" } ])
      elsif rule_set.unverified?
        add(list, "rule_set_unverified", "FY #{financial_year} statutory values not yet signed off by Finance", 1, "warning",
            [ { label: "Review rule set", link: "/statutory/#{rule_set.id}" } ])
      end
    end
    list
  end

  def add(list, key, label, count, severity, items)
    list << { key:, label:, count:, severity:, items: } if count.positive?
  end
end
