# frozen_string_literal: true

# One-time migration from HR's spreadsheet: creates employees and approved
# compensations for the whole organization, so it needs organization-wide
# access plus the permissions to create both.
class ImportPolicy < ApplicationPolicy
  def template? = create?
  def create? = can?("employees.create") && can?("salaries.create") && user.org_wide?
end
