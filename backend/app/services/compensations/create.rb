# frozen_string_literal: true

module Compensations
  # HR proposes a compensation (pending). Someone else approves it.
  class Create < ApplicationService
    FIELDS = %i[annual_ctc currency effective_from salary_structure_id].freeze

    def initialize(actor:, employee:, attributes:)
      @actor = actor
      @employee = employee
      @attributes = attributes.to_h.symbolize_keys.slice(*FIELDS)
    end

    def call
      compensation = @employee.compensations.new(@attributes.merge(created_by: @actor, status: :pending))
      compensation.currency ||= @employee.country_code == "IN" ? "INR" : "USD"
      authorize!(@actor, compensation, :create?, action: "compensation.create")
      Compensations.check_structure_fits!(compensation)

      Compensation.transaction do
        compensation.save!
        AuditLogger.log(action: "compensation.create", actor: @actor, resource: compensation,
                        metadata: { employee_id: @employee.id, annual_ctc: compensation.annual_ctc.to_s,
                                    currency: compensation.currency, effective_from: compensation.effective_from.to_s,
                                    salary_structure_id: compensation.salary_structure_id })
      end
      compensation
    end
  end
end
