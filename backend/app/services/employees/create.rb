# frozen_string_literal: true

module Employees
  class Create < ApplicationService
    def initialize(actor:, attributes:)
      @actor = actor
      @attributes = attributes
    end

    def call
      employee = Employee.new(@attributes)
      authorize!(@actor, employee, :create?, action: "employee.create")
      Employee.transaction do
        employee.save!
        AuditLogger.log(action: "employee.create", actor: @actor, resource: employee,
                        metadata: { department_id: employee.department_id, country_code: employee.country_code })
      end
      employee
    end
  end
end
