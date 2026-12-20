# frozen_string_literal: true

module Payroll
  # Splits an annual CTC into annual component amounts using a salary
  # structure. Pure: takes plain data, returns plain data.
  #
  # When the structure's CTC includes employer contributions (the usual
  # Indian "cost to company"), employer PF, employer ESI and gratuity are
  # carved out of the CTC first and the balancing component (e.g. Special
  # Allowance) absorbs the rest, so the annual amounts always add up to
  # exactly the CTC.
  #
  # structure: { name:, version:, ctc_includes_employer_contributions:,
  #              components: [{ component: {code:, name:, kind:, taxable:, prorate_on_lop:, pf_wage:, esi_wage:,
  #                                         display_order:}, calc_type:, value:, base_code: }] }
  class Breakdown
    Result = Data.define(:annual_ctc, :earnings, :employer_contributions, :trace) do
      def annual_gross = Money.sum(earnings.map(&:amount))
      def annual_employer_contributions = Money.sum(employer_contributions.map(&:amount))
      def monthly_gross = Money.paise(annual_gross / 12)
      def monthly(line) = Money.paise(line.amount / 12)
      def earning(code) = earnings.find { |l| l.code == code }
    end

    def self.call(...) = new(...).call

    def initialize(structure:, annual_ctc:, rules:, pf_applicable: true, statutory_components: {})
      @structure = structure.deep_symbolize_keys
      @ctc = Money.d(annual_ctc)
      @rules = rules
      @pf_applicable = pf_applicable
      @statutory_components = statutory_components
      @trace = []
    end

    def call
      raise Error, "CTC must be greater than zero" unless @ctc.positive?

      rules = @structure.fetch(:components)
      balancing = rules.select { |r| r[:calc_type] == "balancing" }
      raise Error, "Structure needs exactly one balancing component" unless balancing.size == 1

      amounts = {}
      rules.each do |rule|
        next if rule[:calc_type] == "balancing"

        amounts[rule[:component][:code]] = fixed_amount(rule, amounts)
      end

      includes_er = @structure.fetch(:ctc_includes_employer_contributions, true)
      pf_wage_annual = Money.sum(rules.select { |r| r[:component][:pf_wage] && r[:calc_type] != "balancing" }
                                      .map { |r| amounts[r[:component][:code]] })
      employer = employer_contributions(pf_wage_annual)
      known = Money.sum(amounts.values)

      er_total = includes_er ? Money.sum(employer.values) : Money::ZERO
      esi_er = includes_er ? esi_employer(@ctc - er_total) : Money::ZERO
      employer["esi_employer"] = esi_er if esi_er.positive?
      balance = @ctc - known - er_total - esi_er
      bal_rule = balancing.first
      if balance.negative?
        raise Error, "Structure doesn't fit a CTC of #{@ctc.to_s('F')}: the other components exceed it by " \
                     "#{(-balance).to_s('F')} a year"
      end

      amounts[bal_rule[:component][:code]] = balance
      @trace << "#{bal_rule[:component][:code]} = CTC − other components#{includes_er ? ' − employer contributions' : ''} = #{balance.to_s('F')}"

      earnings = rules.map { |r| line_for(r[:component], amounts.fetch(r[:component][:code])) }
      if !includes_er && employer.any?
        @trace << "CTC excludes employer contributions: they are paid on top of the CTC"
      end
      Result.new(annual_ctc: @ctc, earnings:, employer_contributions: employer_lines(employer), trace: @trace)
    end

    private

    def fixed_amount(rule, amounts)
      code = rule[:component][:code]
      value = Money.d(rule[:value])
      amount = case rule[:calc_type]
      when "percent_of_ctc" then Money.rupees(Money.pct(@ctc, value))
      when "percent_of_component"
        base = amounts.fetch(rule[:base_code]) { raise Error, "#{code}: base component #{rule[:base_code]} must come first" }
        Money.rupees(Money.pct(base, value))
      when "fixed" then Money.rupees(value * 12) # fixed values are monthly amounts
      else raise Error, "#{code}: unknown calculation type #{rule[:calc_type]}"
      end
      @trace << "#{code} = #{describe(rule)} = #{amount.to_s('F')}"
      amount
    end

    def describe(rule)
      v = Money.d(rule[:value]).to_s("F")
      case rule[:calc_type]
      when "percent_of_ctc" then "#{v}% of CTC"
      when "percent_of_component" then "#{v}% of #{rule[:base_code]}"
      else "#{v} a month × 12"
      end
    end

    # Annual employer PF and gratuity, from the monthly PF wage.
    def employer_contributions(pf_wage_annual)
      result = {}
      monthly_wage = pf_wage_annual / 12
      if @pf_applicable && monthly_wage.positive?
        pf = @rules.pf
        base = pf["contribute_on_actual_wage"] ? monthly_wage : [ monthly_wage, Money.d(pf["wage_ceiling"]) ].min
        result["pf_employer"] = Money.rupees(Money.pct(base, pf["employer_rate"])) * 12
        @trace << "Employer PF = #{pf['employer_rate']}% of #{Money.paise(base).to_s('F')} PF wage a month × 12 = #{result['pf_employer'].to_s('F')}"
      end
      if @rules.gratuity_rate.positive? && pf_wage_annual.positive?
        result["gratuity"] = Money.rupees(Money.pct(pf_wage_annual, @rules.gratuity_rate))
        @trace << "Gratuity = #{@rules.gratuity_rate.to_s('F')}% of annual Basic + DA = #{result['gratuity'].to_s('F')}"
      end
      result
    end

    # ESI applies while monthly gross is within the ceiling. Gross depends on
    # ESI (CTC = gross + ESI), so solve gross = available / (1 + rate).
    def esi_employer(available_for_gross)
      esi = @rules.esi
      rate = Money.d(esi["employer_rate"]) / 100
      gross = available_for_gross / (1 + rate)
      return Money::ZERO if gross / 12 > Money.d(esi["gross_ceiling"])

      amount = Money.rupees(available_for_gross - gross)
      @trace << "Employer ESI = #{esi['employer_rate']}% of gross (gross #{Money.paise(gross / 12).to_s('F')} a month is within the #{esi['gross_ceiling']} ceiling) = #{amount.to_s('F')}"
      amount
    end

    def line_for(component, amount)
      Line.build(code: component[:code], name: component[:name], kind: "earning", amount:,
                 taxable: component.fetch(:taxable, true), display_order: component.fetch(:display_order, 100),
                 pf_wage: component.fetch(:pf_wage, false), esi_wage: component.fetch(:esi_wage, true),
                 prorate_on_lop: component.fetch(:prorate_on_lop, true))
    end

    def employer_lines(employer)
      employer.map { |code, amount| StatutoryComponents.line(code, amount, @statutory_components) }
              .sort_by(&:display_order)
    end
  end
end
