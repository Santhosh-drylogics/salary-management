# frozen_string_literal: true

module Compensations
  # Withdraw a pending proposal.
  class Destroy < ApplicationService
    def initialize(actor:, compensation:)
      @actor = actor
      @compensation = compensation
    end

    def call
      authorize!(@actor, @compensation, :destroy?, action: "compensation.destroy")
      @compensation.destroy!
      AuditLogger.log(action: "compensation.destroy", actor: @actor, resource: @compensation,
                      metadata: { annual_ctc: @compensation.annual_ctc.to_s, employee_id: @compensation.employee_id })
    end
  end
end
