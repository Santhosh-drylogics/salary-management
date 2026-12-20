# frozen_string_literal: true

# Splits a run into batches of employees and computes them in parallel
# (one ComputePayrollBatchJob per batch). The last batch to finish
# finalizes the run.
class ComputePayrollRunJob < ApplicationJob
  BATCH_SIZE = 250
  queue_as :payroll

  def perform(run_id)
    run = PayrollRun.find(run_id)
    return unless run.computing?

    ids = PayrollRuns::ContextLoader.eligible_employees(run).order(:id).pluck(:id)
    PayrollRun.transaction do
      run.payroll_entries.delete_all
      run.update!(total_employees: ids.size, computed_count: 0, error_count: 0)
    end
    return ComputePayrollBatchJob.finalize(run) if ids.empty?

    ids.each_slice(BATCH_SIZE) { |batch| ComputePayrollBatchJob.perform_later(run.id, batch) }
  rescue StandardError => e
    PayrollRun.where(id: run_id, status: "computing").update_all(status: "failed", totals: { error: e.message }, updated_at: Time.current)
    raise
  end
end
