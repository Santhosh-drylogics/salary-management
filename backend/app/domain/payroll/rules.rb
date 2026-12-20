# frozen_string_literal: true

module Payroll
  # Read-only view over a statutory rule set's params (string-keyed JSON).
  class Rules
    attr_reader :params

    def initialize(params)
      @params = params.deep_stringify_keys.freeze
    end

    def dig(*keys) = params.dig(*keys.map(&:to_s))
    def num(*keys) = Money.d(dig(*keys) || 0)

    def proration_basis = dig(:proration, :basis) || "calendar"
    def pf = params.fetch("pf")
    def esi = params.fetch("esi")
    def gratuity_rate = num(:gratuity, :rate)
    def professional_tax(state) = state && dig(:professional_tax, state)
    def regime(name) = dig(:income_tax, :regimes, name.to_s) || raise(Error, "No income-tax rules for the #{name} regime")
    def cess_rate = num(:income_tax, :cess_rate)
    def declaration_categories = dig(:income_tax, :declaration_categories) || {}
    def hra = dig(:income_tax, :hra) || {}
    def unverified? = params["unverified"] == true
  end
end
