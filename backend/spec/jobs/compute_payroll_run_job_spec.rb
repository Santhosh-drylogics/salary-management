require "rails_helper"

RSpec.describe ComputePayrollRunJob do
  include ActiveJob::TestHelper

  let(:run) { PayrollRun.new(id: 11, status: "computing", period: Date.new(2026, 4, 1)) }
  let(:entries) { double("payroll_entries", delete_all: 0) }

  before do
    allow(PayrollRun).to receive(:find).with(11).and_return(run)
    allow(PayrollRun).to receive(:transaction).and_yield
    allow(run).to receive_messages(payroll_entries: entries, update!: true)
    allow(ComputePayrollBatchJob).to receive(:finalize)
  end

  def eligible(ids)
    relation = double("eligible employees")
    allow(relation).to receive(:order).with(:id).and_return(double(pluck: ids))
    allow(PayrollRuns::ContextLoader).to receive(:eligible_employees).with(run).and_return(relation)
  end

  it "runs on the payroll queue" do
    expect(described_class.new.queue_name).to eq("payroll")
  end

  it "does nothing unless the run is computing (idempotent re-delivery)" do
    run.status = "computed"
    allow(PayrollRuns::ContextLoader).to receive(:eligible_employees)

    expect { described_class.perform_now(11) }.not_to have_enqueued_job
    expect(PayrollRuns::ContextLoader).not_to have_received(:eligible_employees)
    expect(run).not_to have_received(:update!)
  end

  it "resets progress and fans out one batch job per BATCH_SIZE employees" do
    ids = (1..(described_class::BATCH_SIZE * 2 + 1)).to_a
    eligible(ids)

    expect { described_class.perform_now(11) }.to have_enqueued_job(ComputePayrollBatchJob).exactly(3).times.on_queue("payroll")
    expect(entries).to have_received(:delete_all)
    expect(run).to have_received(:update!).with(total_employees: ids.size, computed_count: 0, error_count: 0)
    expect(enqueued_jobs.map { |j| j["arguments"].last.size }).to eq([ 250, 250, 1 ])
    expect(enqueued_jobs.first["arguments"].first).to eq(11)
    expect(ComputePayrollBatchJob).not_to have_received(:finalize)
  end

  it "finalizes straight away when nobody is eligible" do
    eligible([])

    expect { described_class.perform_now(11) }.not_to have_enqueued_job
    expect(run).to have_received(:update!).with(total_employees: 0, computed_count: 0, error_count: 0)
    expect(ComputePayrollBatchJob).to have_received(:finalize).with(run)
  end

  it "marks a computing run failed and re-raises on error" do
    allow(PayrollRuns::ContextLoader).to receive(:eligible_employees).and_raise(RuntimeError, "db down")
    failing = double("computing runs")
    allow(PayrollRun).to receive(:where).with(id: 11, status: "computing").and_return(failing)
    allow(failing).to receive(:update_all)

    freeze_time do
      expect { described_class.perform_now(11) }.to raise_error(RuntimeError, "db down")
      expect(failing).to have_received(:update_all)
        .with(status: "failed", totals: { error: "db down" }, updated_at: Time.current)
    end
  end
end
