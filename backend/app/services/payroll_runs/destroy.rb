# frozen_string_literal: true

module PayrollRuns
  # Discards an unapproved run (and its inputs and entries).
  class Destroy < ApplicationService
    def initialize(actor:, run:)
      @actor = actor
      @run = run
    end

    def call
      authorize!(@actor, @run, :destroy?, action: "payroll_run.destroy")
      @run.destroy!
      AuditLogger.log(action: "payroll_run.destroy", actor: @actor, resource: @run, metadata: { period: @run.period.to_s })
    end
  end
end
