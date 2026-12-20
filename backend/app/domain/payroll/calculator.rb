# frozen_string_literal: true

module Payroll
  # Computes one employee's pay for one month. Pure: everything it needs is
  # in the Context (built by the application from the database); it returns
  # line items, totals and a human-readable trace of every step.
  class Calculator
    # segments: compensations in force during the month, as
    #   [{ from:, to:, breakdown: Breakdown::Result, compensation_id: }]
    # one_offs: [{ label:, kind: "earning"|"deduction", amount:, taxable: }]
    # arrears:  [{ label:, amount: }] (taxable earnings)
    # ytd: { taxable:, tds:, pf_employee:, pt:, salary_for_hra:, hra:, months: } from approved runs this FY
    Context = Data.define(:period, :employee, :segments, :lop_days, :one_offs, :arrears, :declaration, :ytd,
                          :rules, :statutory_components, :esi_period_start_gross) do
      def self.build(**attrs)
        new(**{ lop_days: 0, one_offs: [], arrears: [], declaration: nil, ytd: {}, statutory_components: {},
                esi_period_start_gross: nil }.merge(attrs))
      end
    end

    Result = Data.define(:lines, :gross, :total_deductions, :net_pay, :employer_cost, :paid_days, :lop_days,
                         :trace, :snapshot) do
      def line(code) = lines.find { |l| l.code == code }
      def amount(code) = line(code)&.amount || Money::ZERO
    end

    def self.call(context) = new(context).call

    def initialize(context)
      @c = context
      @rules = context.rules
      @employee = context.employee.symbolize_keys
      @trace = []
    end

    def call
      period_start = @c.period
      period_end = period_start.end_of_month
      from = [ period_start, @employee[:date_of_joining] ].compact.max
      to = [ period_end, @employee[:date_of_leaving] ].compact.min
      raise Error, "Not employed during #{period_start.strftime('%B %Y')}" if from > to

      days_in_month = period_end.day
      employed_days = (to - from).to_i + 1
      lop = Money.d(@c.lop_days)
      raise Error, "LOP days (#{lop.to_s('F')}) exceed days employed (#{employed_days})" if lop > employed_days

      base_days, worked = proration_days(days_in_month, employed_days)
      paid_days = [ worked - lop, Money::ZERO ].max
      ratio = paid_days / base_days
      @trace << "Employed #{from} – #{to} (#{employed_days} of #{days_in_month} days); LOP #{lop.to_s('F')}; " \
                "paid #{paid_days.to_s('F')} of #{base_days} days (#{@rules.proration_basis} basis)"

      earnings = prorated_earnings(from, to, employed_days, days_in_month, ratio)
      earnings += Array(@c.arrears).each_with_index.map do |a, i|
        Line.build(code: "ARREARS_#{i + 1}", name: a[:label], kind: "earning", amount: Money.rupees(a[:amount]),
                   taxable: true, display_order: 400 + i, esi_wage: false)
      end
      one_off_earnings, one_off_deductions = one_off_lines
      earnings += one_off_earnings
      earnings.reject! { |l| l.amount.zero? }
      gross = Money.sum(earnings.map(&:amount))
      @trace << "Gross pay #{gross.to_s('F')}"

      latest = @c.segments.max_by { |s| s[:from] }[:breakdown]
      pf = Statutory::ProvidentFund.call(pf_wage: Money.sum(earnings.select(&:pf_wage).map(&:amount)), rules: @rules,
                                         applicable: !@employee[:pf_opted_out])
      esi = Statutory::EmployeeStateInsurance.call(
        esi_wage: Money.sum(earnings.select(&:esi_wage).map(&:amount)), full_month_gross: latest.monthly_gross,
        period_start_gross: @c.esi_period_start_gross, rules: @rules
      )
      pt = Statutory::ProfessionalTax.call(state: @employee[:work_state], month: period_start.month, gross:, rules: @rules)
      @trace.concat(pf.trace + esi.trace + pt.trace)

      gratuity = Money::ZERO
      if latest.employer_contributions.any? { |l| l.code == StatutoryComponents.line("gratuity", 0, sc).code }
        gratuity = Money.rupees(Money.pct(pf.wage, @rules.gratuity_rate))
        @trace << "Gratuity accrual #{@rules.gratuity_rate.to_s('F')}% of #{pf.wage.to_s('F')} = #{gratuity.to_s('F')}"
      end

      tax = tax_projection(period_start, earnings, pf, pt, latest)
      @trace.concat(tax.trace)

      deductions = [
        StatutoryComponents.line("pf_employee", pf.employee, sc),
        StatutoryComponents.line("esi_employee", esi.employee, sc),
        StatutoryComponents.line("pt", pt.amount, sc),
        StatutoryComponents.line("tds", tax.monthly_tds, sc)
      ] + one_off_deductions
      deductions.reject! { |l| l.amount.zero? }
      employer = [
        StatutoryComponents.line("pf_employer", pf.employer, sc),
        StatutoryComponents.line("esi_employer", esi.employer, sc),
        StatutoryComponents.line("gratuity", gratuity, sc)
      ].reject { |l| l.amount.zero? }

      total_deductions = Money.sum(deductions.map(&:amount))
      net = gross - total_deductions
      raise Error, "Deductions (#{total_deductions.to_s('F')}) exceed gross pay (#{gross.to_s('F')})" if net.negative?

      employer_cost = gross + Money.sum(employer.map(&:amount))
      @trace << "Net pay #{net.to_s('F')}; employer cost #{employer_cost.to_s('F')}"
      Result.new(
        lines: (earnings + deductions + employer).sort_by(&:display_order), gross:, total_deductions:, net_pay: net,
        employer_cost:, paid_days:, lop_days: lop, trace: @trace,
        snapshot: snapshot(ratio:, paid_days:, base_days:, pf:, esi:, tax:, earnings:)
      )
    end

    private

    def sc = @c.statutory_components

    def proration_days(days_in_month, employed_days)
      return [ days_in_month, Money.d(employed_days) ] unless @rules.proration_basis == "fixed_30"

      [ 30, Money.d(employed_days == days_in_month ? 30 : [ employed_days, 30 ].min) ]
    end

    # Each compensation segment contributes its share of the month; LOP
    # reduces components that prorate on LOP.
    def prorated_earnings(from, to, employed_days, days_in_month, ratio)
      raise Error, "No approved compensation in force during this month" if @c.segments.empty?

      acc = {}
      covered = 0
      @c.segments.sort_by { |s| s[:from] }.each do |seg|
        s_from = [ seg[:from], from ].max
        s_to = [ seg[:to] || to, to ].min
        next if s_from > s_to

        days = (s_to - s_from).to_i + 1
        covered += days
        seg[:breakdown].earnings.each do |line|
          monthly = line.amount / 12
          factor = line.prorate_on_lop ? ratio * days / employed_days : Money.d(days) / days_in_month
          acc[line.code] = (acc[line.code] || line.with_amount(0)).then { |l| l.with_amount(l.amount + (monthly * factor)) }
        end
      end
      raise Error, "No approved compensation in force during this month" if covered.zero?

      @trace << "#{employed_days - covered} employed day(s) not covered by an approved compensation are unpaid" if covered < employed_days
      if @c.segments.size > 1
        @trace << "Compensation changed during the month: #{@c.segments.size} segments prorated by days"
      end
      acc.values.map { |l| l.with_amount(Money.rupees(l.amount)) }
    end

    def one_off_lines
      earnings = []
      deductions = []
      Array(@c.one_offs).each_with_index do |item, i|
        item = item.symbolize_keys
        if item[:kind] == "earning"
          earnings << Line.build(code: "ONEOFF_E#{i + 1}", name: item[:label], kind: "earning",
                                 amount: Money.rupees(item[:amount]), taxable: item.fetch(:taxable, true),
                                 display_order: 450 + i, esi_wage: false)
        else
          deductions << Line.build(code: "ONEOFF_D#{i + 1}", name: item[:label], kind: "deduction",
                                   amount: Money.rupees(item[:amount]), display_order: 550 + i)
        end
      end
      [ earnings, deductions ]
    end

    def tax_projection(period, earnings, pf, pt, latest)
      hra_cfg = @rules.hra
      pick = ->(lines, codes) { Money.sum(lines.select { |l| codes.include?(l.code) }.map(&:amount)) }
      monthly_lines = latest.earnings.map { |l| l.with_amount(l.amount / 12) }
      full_pf = Statutory::ProvidentFund.call(pf_wage: Money.sum(monthly_lines.select(&:pf_wage).map(&:amount)),
                                              rules: @rules, applicable: !@employee[:pf_opted_out])
      declaration = (@c.declaration || {}).symbolize_keys
      TaxProjection.call(
        rules: @rules,
        regime: declaration[:regime] || @employee[:tax_regime] || "new",
        declaration:,
        months_remaining: months_remaining(period),
        ytd: @c.ytd.symbolize_keys,
        current: {
          taxable: Money.sum(earnings.select(&:taxable).map(&:amount)), pf_employee: pf.employee, pt: pt.amount,
          salary_for_hra: pick.call(earnings, hra_cfg["salary_components"] || []),
          hra: pick.call(earnings, [ hra_cfg["hra_component"] ])
        },
        future_monthly: {
          taxable: Money.sum(monthly_lines.select(&:taxable).map(&:amount)), pf_employee: full_pf.employee,
          pt: Statutory::ProfessionalTax.annual(state: @employee[:work_state], gross: latest.monthly_gross, rules: @rules) / 12,
          salary_for_hra: pick.call(monthly_lines, hra_cfg["salary_components"] || []),
          hra: pick.call(monthly_lines, [ hra_cfg["hra_component"] ])
        }
      )
    end

    # Months from this one to the end of the financial year (March), or to
    # the leaving month if the employee leaves earlier in the year.
    def months_remaining(period)
      fy_end = Date.new(period.month >= 4 ? period.year + 1 : period.year, 3, 1)
      last = @employee[:date_of_leaving] && @employee[:date_of_leaving] < fy_end.end_of_month ? @employee[:date_of_leaving].beginning_of_month : fy_end
      ((last.year * 12) + last.month) - ((period.year * 12) + period.month) + 1
    end

    def snapshot(ratio:, paid_days:, base_days:, pf:, esi:, tax:, earnings:)
      {
        paid_ratio: ratio.round(6).to_s("F"), paid_days: paid_days.to_s("F"), base_days:,
        compensations: @c.segments.map do |s|
          { compensation_id: s[:compensation_id], from: s[:from], to: s[:to], annual_ctc: s[:breakdown].annual_ctc.to_s("F") }
        end,
        regular_earnings: earnings.reject { |l| l.code.start_with?("ARREARS_", "ONEOFF_") }.to_h { |l| [ l.code, l.amount.to_s("F") ] },
        pf: { wage: pf.wage.to_s("F"), eps: pf.eps.to_s("F"), epf_employer: pf.epf_employer.to_s("F") },
        esi: { covered: esi.covered, wage: esi.wage.to_s("F") },
        tax: tax.to_h,
        ytd_tax_figures: { taxable: tax.projected[:taxable].to_s("F") },
        arrears: Array(@c.arrears).map { |a| a.except(:label).merge(label: a[:label], amount: Money.d(a[:amount]).to_s("F")) },
        rules_unverified: @rules.unverified?
      }
    end
  end
end
