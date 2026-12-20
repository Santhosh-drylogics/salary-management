# frozen_string_literal: true

class EmployeePolicy < ApplicationPolicy
  BASE_ATTRIBUTES = %i[employee_code first_name last_name email department_id designation_id country_code active].freeze
  STATUTORY_ATTRIBUTES = %i[date_of_joining date_of_leaving pan uan esi_number work_state bank_account_number ifsc
                            pf_opted_out tax_regime].freeze

  def index? = can?("employees.read")
  def export? = index?
  # Collection-level check (before the record exists); create? adds the scope check.
  def new? = can?("employees.create")
  def show? = can?("employees.read") && in_scope?
  def update? = can?("employees.update") && in_scope?
  def destroy? = can?("employees.delete") && in_scope?
  # Salary breakdown preview for a CTC that isn't saved yet.
  def preview_breakdown? = can?("salaries.create") && in_scope?

  # On create the record is the unsaved employee; its department/country
  # must fall within the actor's scope so a scoped user cannot create
  # employees in someone else's department or country.
  def create? = can?("employees.create") && in_scope?

  # Full PAN and bank account number; everyone else sees them masked.
  def read_pii? = can?("employees.pii.read")

  def permitted_attributes = BASE_ATTRIBUTES + STATUTORY_ATTRIBUTES

  private

  def in_scope? = record.is_a?(Employee) && scopes.covers?(record)

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.permission?("employees.read")

      user.access_scope_resolver.employees(scope)
    end
  end
end
