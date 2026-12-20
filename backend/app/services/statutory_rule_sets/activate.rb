# frozen_string_literal: true

module StatutoryRuleSets
  # Makes a draft the active rule set for its financial year; the previously
  # active version is retired. Payroll runs keep the version they used.
  class Activate < ApplicationService
    def initialize(actor:, rule_set:)
      @actor = actor
      @rule_set = rule_set
    end

    def call
      authorize!(@actor, @rule_set, :activate?, action: "statutory_rule_set.activate")
      StatutoryRuleSet.transaction do
        previous = StatutoryRuleSet.where(country_code: @rule_set.country_code, financial_year: @rule_set.financial_year)
                                   .active.lock.first
        previous&.update!(status: :retired)
        @rule_set.update!(status: :active, activated_by: @actor, activated_at: Time.current)
        AuditLogger.log(action: "statutory_rule_set.activate", actor: @actor, resource: @rule_set,
                        metadata: { financial_year: @rule_set.financial_year, version: @rule_set.version,
                                    retired_version: previous&.version,
                                    changes: StatutoryRuleSets.diff(previous&.params || {}, @rule_set.params) })
      end
      @rule_set
    end
  end
end
