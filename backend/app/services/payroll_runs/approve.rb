# frozen_string_literal: true

module PayrollRuns
  # Approves and locks a computed run (maker-checker: not the preparer).
  # After this, a database trigger rejects any change to its entries.
  class Approve < ApplicationService
    def initialize(actor:, run:)
      @actor = actor
      @run = run
    end

    def call
      authorize!(@actor, @run, :approve?, action: "payroll_run.approve")
      PayrollRun.transaction do
        @run.lock!
        authorize!(@actor, @run, :approve?, action: "payroll_run.approve")
        raise Invalid, "#{@run.error_count} employee(s) have errors; fix them and recompute first" if @run.error_count.positive?
        raise Invalid, "Inputs changed after the last computation; recompute first" if @run.needs_recompute?
        raise Invalid, "The run has no entries" if @run.computed_count.zero?

        @run.update!(status: :approved, approved_by: @actor, approved_at: Time.current)
        AuditLogger.log(action: "payroll_run.approve", actor: @actor, resource: @run,
                        metadata: { period: @run.period.to_s, totals: @run.totals, prepared_by_id: @run.prepared_by_id })
      end
      @run
    end
  end
end
