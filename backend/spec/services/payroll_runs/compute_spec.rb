require "rails_helper"

RSpec.describe PayrollRuns::Compute do
  include ActiveJob::TestHelper

  let(:actor) { create(:user, :hr_admin) }
  let(:earlier_preparer) { create(:user, :super_admin) }
  let(:run) do
    payroll_run!(status: "failed", prepared_by: earlier_preparer, needs_recompute: true, computed_count: 5, error_count: 2,
                 total_employees: 7, computed_at: 1.day.ago)
  end

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "marks the run computing, makes the actor its preparer, resets progress and enqueues the job" do
    expect { described_class.call(actor:, run:) }.to have_enqueued_job(ComputePayrollRunJob).with(run.id)

    run.reload
    expect(run).to be_computing
    expect(run.prepared_by).to eq(actor)
    expect(run).to have_attributes(needs_recompute: false, computed_count: 0, error_count: 0, total_employees: 0,
                                   computed_at: nil)
    expect(AuditLogger).to have_received(:log)
      .with(action: "payroll_run.compute", actor:, resource: run, metadata: { period: "2026-04-01" })
  end

  it "returns the run" do
    expect(described_class.call(actor:, run:)).to equal(run)
  end

  it "refuses an actor without payroll.prepare, before touching the run" do
    finance = create(:user, :finance_manager)
    expect { described_class.call(actor: finance, run:) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(ComputePayrollRunJob).not_to have_been_enqueued
    expect(run.reload).to be_failed
    expect(AuditLogger).to have_received(:denied)
      .with(action: "payroll_run.compute", actor: finance, resource: run,
            metadata: { query: "compute?", source: "PayrollRuns::Compute" })
  end

  it "refuses an approved run" do
    approve_run!(run)
    expect { described_class.call(actor:, run:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
  end

  it "re-checks under the row lock: a run another request started computing is refused and left alone" do
    allow(run).to receive(:lock!).and_wrap_original do |original, *args|
      PayrollRun.where(id: run.id).update_all(status: "computing", prepared_by_id: earlier_preparer.id)
      original.call(*args)
    end

    expect { described_class.call(actor:, run:) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(ComputePayrollRunJob).not_to have_been_enqueued
    expect(run.reload.prepared_by).to eq(earlier_preparer)
    expect(AuditLogger).not_to have_received(:log)
  end

  it "rolls back and enqueues nothing when auditing fails" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, run:) }
      .to raise_error(ActiveRecord::RecordInvalid)
    expect(ComputePayrollRunJob).not_to have_been_enqueued
    expect(run.reload).to be_failed
    expect(run.prepared_by).to eq(earlier_preparer)
  end
end
