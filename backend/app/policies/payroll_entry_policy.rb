# frozen_string_literal: true

class PayrollEntryPolicy < ApplicationPolicy
  def index? = can?("payroll.read")
  def show? = index? && record.is_a?(PayrollEntry) && scopes.covers?(record.employee)
  def payslip? = show? && record.payroll_run.approved?

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.permission?("payroll.read")

      user.access_scope_resolver.employee_records(scope)
    end
  end
end
