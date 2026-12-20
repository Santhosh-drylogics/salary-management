# frozen_string_literal: true

class StatutoryRuleSetPolicy < ApplicationPolicy
  # Rule sets hold no personal data; anyone working with pay may read them.
  def index? = can?("statutory_settings.manage") || can?("payroll.read") || can?("tax_declarations.read")
  def show? = index?
  def create? = can?("statutory_settings.manage")
  def update? = create? && record.is_a?(StatutoryRuleSet) && record.draft?
  def destroy? = update?
  def activate? = create? && record.is_a?(StatutoryRuleSet) && record.draft?

  class Scope < ApplicationPolicy::Scope
    def resolve = StatutoryRuleSetPolicy.new(user, StatutoryRuleSet).index? ? scope.all : scope.none
  end
end
