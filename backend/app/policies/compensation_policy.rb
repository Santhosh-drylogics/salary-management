# frozen_string_literal: true

class CompensationPolicy < ApplicationPolicy
  def index? = can?("salaries.read")
  def new? = can?("salaries.create")
  def show? = can?("salaries.read") && in_scope?
  def breakdown? = show?
  def create? = can?("salaries.create") && in_scope?
  # Approved compensation is immutable history; a revision is a new record.
  def update? = can?("salaries.update") && in_scope? && record.pending?
  def destroy? = update?
  # Maker-checker: the proposer can never approve their own proposal.
  def approve? = can?("salaries.approve") && in_scope? && record.pending? && record.created_by_id != user.id

  private

  def in_scope? = record.is_a?(Compensation) && scopes.covers?(record.employee)

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.permission?("salaries.read")

      user.access_scope_resolver.employee_records(scope)
    end
  end
end
