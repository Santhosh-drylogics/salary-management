# frozen_string_literal: true

module Compensations
  class Update < ApplicationService
    EDITABLE = %i[annual_ctc currency effective_from salary_structure_id].freeze

    def initialize(actor:, compensation:, attributes:)
      @actor = actor
      @compensation = compensation
      @requested = attributes.to_h.symbolize_keys
    end

    def call
      authorize!(@actor, @compensation, :update?, action: "compensation.update")
      forbidden = @requested.keys - EDITABLE
      if forbidden.any?
        deny!(action: "compensation.update", actor: @actor, record: @compensation,
              metadata: { forbidden_attributes: forbidden.map(&:to_s) },
              message: "cannot change #{forbidden.join(', ')}")
      end

      Compensation.transaction do
        @compensation.lock!
        before = @compensation.slice(*EDITABLE).transform_values(&:to_s)
        @compensation.assign_attributes(@requested)
        Compensations.check_structure_fits!(@compensation)
        @compensation.save!
        after = @compensation.slice(*EDITABLE).transform_values(&:to_s)
        AuditLogger.log(action: "compensation.update", actor: @actor, resource: @compensation, metadata: { before:, after: })
      end
      @compensation
    end
  end
end
