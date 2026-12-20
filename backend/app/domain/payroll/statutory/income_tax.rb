# frozen_string_literal: true

module Payroll
  module Statutory
    # Annual income tax on a taxable income for one regime: slab tax, rebate
    # (with marginal relief where the regime allows it), surcharge with
    # marginal relief, then health and education cess.
    class IncomeTax
      Result = Data.define(:taxable_income, :slab_tax, :rebate, :surcharge, :cess, :total, :trace)

      def self.call(taxable_income:, regime:, rules:) = new(taxable_income, regime, rules).call

      def initialize(taxable_income, regime, rules)
        @income = [ Money.rupees(taxable_income), Money::ZERO ].max
        @regime_name = regime.to_s
        @regime = rules.regime(regime)
        @cess_rate = rules.cess_rate
      end

      def call
        slab_tax = slab_tax(@income)
        after_rebate = apply_rebate(slab_tax, @income)
        rebate = slab_tax - after_rebate
        with_surcharge = apply_surcharge(after_rebate, @income)
        surcharge = with_surcharge - after_rebate
        cess = Money.rupees(Money.pct(with_surcharge, @cess_rate))
        total = Money.rupees(with_surcharge + cess)
        trace = [ "Tax (#{@regime_name} regime) on #{@income.to_s('F')}: slab tax #{Money.rupees(slab_tax).to_s('F')}" ]
        trace << "Rebate #{Money.rupees(rebate).to_s('F')}" if rebate.positive?
        trace << "Surcharge #{Money.rupees(surcharge).to_s('F')}" if surcharge.positive?
        trace << "Cess #{@cess_rate.to_s('F')}% = #{cess.to_s('F')}; annual tax #{total.to_s('F')}"
        Result.new(taxable_income: @income, slab_tax: Money.rupees(slab_tax), rebate: Money.rupees(rebate),
                   surcharge: Money.rupees(surcharge), cess:, total:, trace:)
      end

      private

      def slab_tax(income)
        lower = Money::ZERO
        @regime["slabs"].sum(Money::ZERO) do |slab|
          upper = slab["upto"] && Money.d(slab["upto"])
          taxable = [ (upper || income), income ].min - lower
          lower = upper || income
          taxable.positive? ? Money.pct(taxable, slab["rate"]) : Money::ZERO
        end
      end

      def apply_rebate(tax, income)
        rebate = @regime["rebate"]
        limit = Money.d(rebate["income_limit"])
        return [ tax - [ tax, Money.d(rebate["max_rebate"]) ].min, Money::ZERO ].max if income <= limit
        # Marginal relief: tax payable can't exceed the income above the limit.
        return [ tax, income - limit ].min if rebate["marginal_relief"]

        tax
      end

      def apply_surcharge(tax, income)
        bands = @regime["surcharge"].sort_by { |b| Money.d(b["above"]) }
        index = bands.rindex { |b| income > Money.d(b["above"]) }
        return tax if index.nil?

        band = bands[index]
        threshold = Money.d(band["above"])
        full = tax + Money.pct(tax, band["rate"])
        # Marginal relief: the extra tax + surcharge over the threshold can't
        # exceed the extra income over the threshold.
        prev_rate = index.zero? ? 0 : bands[index - 1]["rate"]
        at_threshold = apply_rebate(slab_tax(threshold), threshold)
        cap = at_threshold + Money.pct(at_threshold, prev_rate) + (income - threshold)
        [ full, cap ].min
      end
    end
  end
end
