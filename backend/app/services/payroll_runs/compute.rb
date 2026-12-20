# frozen_string_literal: true

module PayrollRuns
  # Starts (re)computing a run in the background. The user who computes
  # becomes the run's preparer, so they can't also approve it.
  class Compute < ApplicationService
    def initialize(actor:, run:)
      @actor = actor
      @run = run
    end

    def call
      authorize!(@actor, @run, :compute?, action: "payroll_run.compute")
      PayrollRun.transaction do
        @run.lock!
        authorize!(@actor, @run, :compute?, action: "payroll_run.compute")
        @run.update!(status: :computing, prepared_by: @actor, needs_recompute: false, computed_count: 0, error_count: 0,
                     total_employees: 0, computed_at: nil)
        AuditLogger.log(action: "payroll_run.compute", actor: @actor, resource: @run, metadata: { period: @run.period.to_s })
      end
      ComputePayrollRunJob.perform_later(@run.id)
      @run
    end
  end
end
