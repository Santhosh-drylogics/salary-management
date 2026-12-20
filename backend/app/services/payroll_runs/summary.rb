# frozen_string_literal: true

module PayrollRuns
  # Totals for the entries the viewer may see, grouped by department and
  # country, plus per-employee variance against the previous approved run.
  class Summary
    VARIANCE_THRESHOLD = BigDecimal("10") # percent change in net pay

    def initialize(run, entries)
      @run = run
      @entries = entries
    end

    def as_json(*)
      ok = @entries.where(status: "ok")
      {
        totals: totals(ok),
        by_department: grouped(ok.joins(employee: :department), "departments.name"),
        by_country: grouped(ok.joins(:employee), "employees.country_code"),
        by_component: by_component(ok),
        variances: variances(ok)
      }
    end

    private

    def totals(scope)
      row = scope.pick(Arel.sql("COUNT(*), COALESCE(SUM(gross),0), COALESCE(SUM(total_deductions),0), " \
                                "COALESCE(SUM(net_pay),0), COALESCE(SUM(employer_cost),0)"))
      { employees: row[0], gross: row[1].to_s, deductions: row[2].to_s, net_pay: row[3].to_s, employer_cost: row[4].to_s,
        errors: @entries.where(status: "error").count }
    end

    def grouped(scope, column)
      scope.group(Arel.sql(column)).order(Arel.sql(column))
           .pluck(Arel.sql("#{column}, COUNT(*), SUM(gross), SUM(net_pay), SUM(employer_cost)"))
           .map { |name, n, gross, net, cost| { name:, employees: n, gross: gross.to_s, net_pay: net.to_s, employer_cost: cost.to_s } }
    end

    def by_component(scope)
      PayrollLineItem.where(payroll_entry_id: scope.select(:id))
                     .group(:component_code, :name, :kind).order(Arel.sql("MIN(display_order)"))
                     .pluck(:component_code, :name, :kind, Arel.sql("SUM(amount)"))
                     .map { |code, name, kind, amount| { code:, name:, kind:, amount: amount.to_s } }
    end

    def variances(scope)
      previous = PayrollRun.approved.where(period: ...@run.period).order(period: :desc).first
      return [] unless previous

      before = previous.payroll_entries.where(status: "ok").pluck(:employee_id, :net_pay).to_h
      scope.includes(:employee).filter_map do |entry|
        old = before[entry.employee_id]
        change = old&.positive? ? ((entry.net_pay - old) / old * 100).round(1) : nil
        # A percentage needs a non-zero base: from zero, any pay at all is a variance.
        next if old && (change ? change.abs < VARIANCE_THRESHOLD : entry.net_pay == old)

        reason = if old.nil? then "not in #{previous.label}"
        elsif change.nil? then "net pay was #{old} in #{previous.label}"
        else "net pay changed #{change}%"
        end
        { employee_id: entry.employee_id, employee_code: entry.employee.employee_code, name: entry.employee.full_name,
          previous_net_pay: old&.to_s, net_pay: entry.net_pay.to_s, change_percent: change&.to_s, reason: }
      end
    end
  end
end
