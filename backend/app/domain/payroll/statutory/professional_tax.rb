# frozen_string_literal: true

module Payroll
  module Statutory
    # Professional Tax by work state. Monthly states use a slab on the
    # month's gross (with an optional higher February amount). Half-yearly
    # states (e.g. Tamil Nadu) deduct the half-year amount in the configured
    # months, using this month's gross × 6 as the half-year income.
    class ProfessionalTax
      Result = Data.define(:amount, :trace)

      def self.call(state:, month:, gross:, rules:)
        config = rules.professional_tax(state)
        return Result.new(amount: Money::ZERO, trace: [ "PT: no rule for state #{state.presence || '(not set)'}" ]) unless config

        gross = Money.d(gross)
        if config["frequency"] == "half_yearly"
          unless Array(config["deduct_in_months"]).include?(month)
            return Result.new(amount: Money::ZERO, trace: [ "PT (#{state}): half-yearly, not deducted this month" ])
          end

          income = gross * 6
          amount = slab(config["slabs"], income)
          return Result.new(amount:, trace: [ "PT (#{state}): half-year income #{income.to_s('F')} → #{amount.to_s('F')}" ])
        end

        amount = slab(config["slabs"], gross)
        if month == 2 && amount.positive? && config["february_amount"]
          amount = Money.d(config["february_amount"])
        end
        Result.new(amount:, trace: [ "PT (#{state}): monthly gross #{gross.to_s('F')} → #{amount.to_s('F')}" ])
      end

      # Annual PT for a steady monthly gross (used by the salary breakdown).
      def self.annual(state:, gross:, rules:)
        (1..12).sum(Money::ZERO) { |m| call(state:, month: m, gross:, rules:).amount }
      end

      def self.slab(slabs, amount)
        row = slabs.find { |s| amount >= Money.d(s["from"]) && (s["to"].nil? || amount <= Money.d(s["to"])) }
        row ? Money.d(row["amount"]) : Money::ZERO
      end
    end
  end
end
