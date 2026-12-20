# frozen_string_literal: true

module Payroll
  # Monthly TDS by projection: estimate the year's taxable salary as
  # year-to-date + this month + the remaining months at the current rate,
  # compute the annual tax, subtract tax already deducted, and spread the
  # rest evenly over the months left (this one included). The last month of
  # the year (or of employment) deducts exactly what remains.
  #
  # Each figures hash has: taxable, pf_employee, pt, salary_for_hra, hra.
  class TaxProjection
    KEYS = %i[taxable pf_employee pt salary_for_hra hra].freeze
    Result = Data.define(:regime, :projected, :deductions, :taxable_income, :annual_tax, :tds_so_far,
                         :months_remaining, :monthly_tds, :trace) do
      def to_h
        {
          regime:, months_remaining:, projected: projected.transform_values { |v| v.to_s("F") },
          deductions: deductions.map { |label, amount| { label:, amount: amount.to_s("F") } },
          taxable_income: taxable_income.to_s("F"), annual_tax: annual_tax.to_s("F"),
          tds_so_far: tds_so_far.to_s("F"), monthly_tds: monthly_tds.to_s("F")
        }
      end
    end

    def self.call(...) = new(...).call

    def initialize(rules:, regime:, declaration:, months_remaining:, ytd:, current:, future_monthly:, months_in_year: nil)
      @rules = rules
      @regime = regime.to_s
      @declaration = declaration || {}
      @remaining = [ months_remaining.to_i, 1 ].max
      @ytd = normalize(ytd)
      @tds_so_far = Money.d(ytd[:tds] || 0)
      @current = normalize(current)
      @future = normalize(future_monthly)
      @months_in_year = months_in_year || ((ytd[:months] || 0).to_i + @remaining)
    end

    def call
      projected = KEYS.index_with { |k| @ytd[k] + @current[k] + (@future[k] * (@remaining - 1)) }
      regime = @rules.regime(@regime)
      deductions = []
      gross = projected[:taxable]
      deductions << [ "Standard deduction", [ Money.d(regime["standard_deduction"]), gross ].min ]
      deductions << [ "HRA exemption", hra_exemption(projected) ] if regime["hra_exemption"]
      deductions << [ "Professional tax", Money.paise([ projected[:pt], Money.d(2500) ].min) ] if regime["professional_tax_deduction"]
      deductions.concat(declared_deductions(regime, projected))
      deductions.reject! { |_, amount| amount.zero? }

      taxable = [ gross - Money.sum(deductions.map(&:last)), Money::ZERO ].max
      tax = Statutory::IncomeTax.call(taxable_income: taxable, regime: @regime, rules: @rules)
      due = [ tax.total - @tds_so_far, Money::ZERO ].max
      monthly = Money.rupees(due / @remaining)

      trace = [ "Projected taxable salary #{Money.rupees(gross).to_s('F')} (year to date + this month + " \
                "#{@remaining - 1} more month(s) at the current rate)" ]
      deductions.each { |label, amount| trace << "less #{label}: #{Money.rupees(amount).to_s('F')}" }
      trace.concat(tax.trace)
      trace << "Tax already deducted #{@tds_so_far.to_s('F')}; remaining #{due.to_s('F')} over #{@remaining} month(s) → #{monthly.to_s('F')} this month"
      Result.new(regime: @regime, projected:, deductions:, taxable_income: tax.taxable_income, annual_tax: tax.total,
                 tds_so_far: @tds_so_far, months_remaining: @remaining, monthly_tds: monthly, trace:)
    end

    private

    def normalize(hash) = KEYS.index_with { |k| Money.d(hash[k] || 0) }

    def hra_exemption(projected)
      rent = Money.d(@declaration[:monthly_rent] || 0) * @months_in_year
      return Money::ZERO unless rent.positive? && projected[:hra].positive?

      cfg = @rules.hra
      rate = @declaration[:metro_city] ? cfg["metro_rate"] : cfg["non_metro_rate"]
      salary = projected[:salary_for_hra]
      Money.rupees([ projected[:hra], rent - Money.pct(salary, 10), Money.pct(salary, rate) ].min.clamp(Money::ZERO, nil))
    end

    def declared_deductions(regime, projected)
      items = (@declaration[:items] || {}).transform_keys(&:to_s)
      @rules.declaration_categories.filter_map do |code, cat|
        next unless Array(cat["regimes"]).include?(@regime)

        amount = Money.d(items[code] || 0)
        amount += projected[:pf_employee] if code == "80C" && regime["employee_pf_in_80c"]
        amount = [ amount, Money.d(cat["limit"]) ].min if cat["limit"]
        [ cat["label"].split(" – ").first, amount ] if amount.positive?
      end
    end
  end
end
