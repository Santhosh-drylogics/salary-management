# frozen_string_literal: true

module Payroll
  # One component amount. kind: earning | deduction | employer_contribution.
  # The wage flags tell the statutory calculators which earnings count.
  Line = Data.define(:code, :name, :kind, :amount, :taxable, :display_order, :pf_wage, :esi_wage, :prorate_on_lop) do
    def self.build(code:, name:, kind:, amount:, taxable: false, display_order: 100, pf_wage: false, esi_wage: false,
                   prorate_on_lop: true)
      new(code:, name:, kind:, amount: Money.d(amount), taxable:, display_order:, pf_wage:, esi_wage:, prorate_on_lop:)
    end

    def with_amount(amount) = with(amount: Money.d(amount))
    def earning? = kind == "earning"
    def deduction? = kind == "deduction"
    def employer_contribution? = kind == "employer_contribution"

    def to_h
      { code:, name:, kind:, amount: amount.to_s("F"), taxable:, display_order: }
    end
  end
end
