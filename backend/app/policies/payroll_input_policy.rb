# frozen_string_literal: true

class PayrollInputPolicy < ApplicationPolicy
  def update? = can?("payroll.inputs") && record.is_a?(PayrollInput) && scopes.covers?(record.employee) &&
                PayrollRunPolicy.new(user, record.payroll_run).edit_inputs?

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.permission?("payroll.read") || user.permission?("payroll.inputs")

      user.access_scope_resolver.employee_records(scope)
    end
  end
end
