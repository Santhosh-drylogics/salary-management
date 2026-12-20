# frozen_string_literal: true

module Employees
  class Update < ApplicationService
    def initialize(actor:, employee:, attributes:)
      @actor = actor
      @employee = employee
      @attributes = attributes
    end

    def call
      authorize!(@actor, @employee, :update?, action: "employee.update")
      @employee.assign_attributes(@attributes)
      # Re-check with the new values: a scoped user must not move an employee
      # out of (or into) a department/country they do not control.
      authorize!(@actor, @employee, :update?, action: "employee.update")

      Employee.transaction do
        changes = @employee.changes_to_save.transform_values { |(from, to)| { from:, to: } }
        @employee.save!
        AuditLogger.log(action: "employee.update", actor: @actor, resource: @employee, metadata: { changes: })
      end
      @employee
    end
  end
end
