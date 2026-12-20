# frozen_string_literal: true

module StatutoryRuleSets
  # Creates a draft (optionally copied from another version) or edits a
  # draft. Active and retired rule sets are never edited.
  class Save < ApplicationService
    def initialize(actor:, attributes:, rule_set: nil)
      @actor = actor
      @rule_set = rule_set
      @attributes = attributes.to_h.symbolize_keys
    end

    def call
      authorize!(@actor, @rule_set || StatutoryRuleSet, @rule_set ? :update? : :create?, action: "statutory_rule_set.save")
      before = @rule_set&.params
      if @rule_set.nil?
        fy = @attributes.fetch(:financial_year)
        @rule_set = StatutoryRuleSet.new(
          country_code: "IN", financial_year: fy, status: :draft, created_by: @actor,
          version: StatutoryRuleSet.where(country_code: "IN", financial_year: fy).maximum(:version).to_i + 1
        )
      end
      @rule_set.assign_attributes(@attributes.slice(:params, :notes))
      @rule_set.save!
      AuditLogger.log(action: before ? "statutory_rule_set.update" : "statutory_rule_set.create", actor: @actor,
                      resource: @rule_set, metadata: { financial_year: @rule_set.financial_year, version: @rule_set.version,
                                                       changes: StatutoryRuleSets.diff(before || {}, @rule_set.params) })
      @rule_set
    end
  end
end
