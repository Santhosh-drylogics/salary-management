# frozen_string_literal: true

require "bigdecimal"
require "bigdecimal/util"

module Payroll
  # Money helpers. All calculations use BigDecimal; amounts are rounded to
  # whole rupees (half up) when a line item is produced.
  module Money
    ZERO = BigDecimal("0")

    module_function

    def d(value) = value.is_a?(BigDecimal) ? value : BigDecimal(value.to_s)
    def rupees(value) = d(value).round(0, BigDecimal::ROUND_HALF_UP)
    def ceil_rupees(value) = d(value).ceil(0)
    def paise(value) = d(value).round(2, BigDecimal::ROUND_HALF_UP)
    def pct(amount, rate) = d(amount) * d(rate) / 100
    def sum(values) = values.reduce(ZERO) { |acc, v| acc + d(v) }
  end
end
