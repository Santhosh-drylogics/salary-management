require "rails_helper"

RSpec.describe PayrollRuns::Approve do
  let(:preparer) { create(:user, :hr_admin) }
  let(:actor) { create(:user, :finance_manager) }
  let(:run) do
    payroll_run!(status: "computed", prepared_by: preparer, computed_count: 2, total_employees: 2,
                 totals: { "gross" => "200.0", "net_pay" => "150.0" })
  end

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "approves and stamps the run, auditing period, totals and preparer" do
    freeze_time do
      expect(described_class.call(actor:, run:)).to equal(run)

      run.reload
      expect(run).to be_approved
      expect(run.approved_by).to eq(actor)
      expect(run.approved_at).to eq(Time.current)
    end
    expect(AuditLogger).to have_received(:log).with(
      action: "payroll_run.approve", actor:, resource: run,
      metadata: { period: "2026-04-01", totals: { "gross" => "200.0", "net_pay" => "150.0" }, prepared_by_id: preparer.id }
    )
  end

  it "refuses the preparer (maker-checker)" do
    super_admin = create(:user, :super_admin)
    run.update!(prepared_by: super_admin)
    expect { described_class.call(actor: super_admin, run:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(run.reload).to be_computed
    expect(AuditLogger).to have_received(:denied)
      .with(action: "payroll_run.approve", actor: super_admin, resource: run,
            metadata: { query: "approve?", source: "PayrollRuns::Approve" })
  end

  it "refuses an actor without payroll.approve" do
    expect { described_class.call(actor: create(:user, :hr_admin), run:) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
  end

  it "refuses a run that is not computed" do
    run.update!(status: "draft")
    expect { described_class.call(actor:, run:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
  end

  it "re-checks under the row lock: a run recomputed meanwhile is refused" do
    allow(run).to receive(:lock!).and_wrap_original do |original, *args|
      PayrollRun.where(id: run.id).update_all(status: "computing")
      original.call(*args)
    end
    expect { described_class.call(actor:, run:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(AuditLogger).not_to have_received(:log)
  end

  it "refuses a run with employees in error" do
    run.update!(error_count: 1)
    expect { described_class.call(actor:, run:) }
      .to raise_error(ApplicationService::Invalid, "1 employee(s) have errors; fix them and recompute first")
    expect(run.reload).to be_computed
  end

  it "refuses a run whose inputs changed after computing" do
    run.update!(needs_recompute: true)
    expect { described_class.call(actor:, run:) }
      .to raise_error(ApplicationService::Invalid, "Inputs changed after the last computation; recompute first")
  end

  it "refuses a run with no entries" do
    run.update!(computed_count: 0)
    expect { described_class.call(actor:, run:) }.to raise_error(ApplicationService::Invalid, "The run has no entries")
  end

  it "rolls back the approval when auditing fails" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, run:) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(run.reload).to be_computed
    expect(run.approved_by).to be_nil
  end
end
