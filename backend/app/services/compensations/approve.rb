# frozen_string_literal: true

module Compensations
  class Approve < ApplicationService
    def initialize(actor:, compensation:)
      @actor = actor
      @compensation = compensation
    end

    def call
      authorize!(@actor, @compensation, :approve?, action: "compensation.approve")

      Compensation.transaction do
        @compensation.lock!
        authorize!(@actor, @compensation, :approve?, action: "compensation.approve") # re-check after lock
        @compensation.update!(status: :approved, approved_by: @actor, approved_at: Time.current)
        AuditLogger.log(action: "compensation.approve", actor: @actor, resource: @compensation,
                        metadata: { annual_ctc: @compensation.annual_ctc.to_s, currency: @compensation.currency,
                                    effective_from: @compensation.effective_from.to_s,
                                    created_by_id: @compensation.created_by_id })
      end
      @compensation
    end
  end
end
