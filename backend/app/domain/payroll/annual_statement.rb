# frozen_string_literal: true

module Payroll
  # The salary breakdown HR sends to employees: every component per month
  # and per year, employer contributions, estimated statutory deductions and
  # take-home pay, for a steady full year at the given CTC.
  class AnnualStatement
    Row = Data.define(:code, :name, :kind, :monthly, :annual)
    Result = Data.define(:annual_ctc, :rows, :totals, :tax, :trace, :unverified) do
      def section(kind) = rows.select { |r| r.kind == kind }
    end

    def self.call(...) = new(...).call

    def initialize(breakdown:, rules:, employee:, declaration: nil, statutory_components: {})
      @b = breakdown
      @rules = rules
      @employee = employee.symbolize_keys
      @declaration = declaration
      @sc = statutory_components
    end

    def call
      monthly_lines = @b.earnings.map { |l| l.with_amount(l.amount / 12) }
      monthly_gross = Money.sum(monthly_lines.map(&:amount))
      pf = Statutory::ProvidentFund.call(pf_wage: Money.sum(monthly_lines.select(&:pf_wage).map(&:amount)),
                                         rules: @rules, applicable: !@employee[:pf_opted_out])
      esi = Statutory::EmployeeStateInsurance.call(esi_wage: Money.sum(monthly_lines.select(&:esi_wage).map(&:amount)),
                                                   full_month_gross: monthly_gross, period_start_gross: nil, rules: @rules)
      pt_annual = Statutory::ProfessionalTax.annual(state: @employee[:work_state], gross: monthly_gross, rules: @rules)
      hra = @rules.hra
      pick = ->(codes) { Money.sum(monthly_lines.select { |l| codes.include?(l.code) }.map(&:amount)) }
      month = { taxable: Money.sum(monthly_lines.select(&:taxable).map(&:amount)), pf_employee: pf.employee,
                pt: pt_annual / 12, salary_for_hra: pick.call(hra["salary_components"] || []), hra: pick.call([ hra["hra_component"] ]) }
      declaration = (@declaration || {}).symbolize_keys
      tax = TaxProjection.call(rules: @rules, regime: declaration[:regime] || @employee[:tax_regime] || "new",
                               declaration:, months_remaining: 12, ytd: {}, current: month, future_monthly: month)

      rows = @b.earnings.map { |l| row(l.code, l.name, "earning", l.amount) }
      rows += @b.employer_contributions.map { |l| row(l.code, l.name, "employer_contribution", l.amount) }
      deductions = {
        "pf_employee" => pf.employee * 12, "esi_employee" => esi.employee * 12, "pt" => pt_annual, "tds" => tax.annual_tax
      }
      deductions.each do |code, annual|
        next if annual.zero?

        line = StatutoryComponents.line(code, annual, @sc)
        rows << row(line.code, line.name, "deduction", annual)
      end

      gross = @b.annual_gross
      total_deductions = Money.sum(deductions.values)
      net = gross - total_deductions
      totals = {
        gross: pair(gross), employer_contributions: pair(@b.annual_employer_contributions),
        ctc: pair(@b.annual_ctc), deductions: pair(total_deductions), net_pay: pair(net)
      }
      Result.new(annual_ctc: @b.annual_ctc, rows:, totals:, tax: tax.to_h, trace: @b.trace + pf.trace + esi.trace + tax.trace,
                 unverified: @rules.unverified?)
    end

    private

    def row(code, name, kind, annual) = Row.new(code:, name:, kind:, monthly: Money.paise(annual / 12), annual: Money.d(annual))
    def pair(annual) = { monthly: Money.paise(annual / 12), annual: Money.d(annual) }
  end
end
