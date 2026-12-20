require "rails_helper"

RSpec.describe PayrollRuns::Destroy do
  include_context "payroll setup"

  let(:actor) { create(:user, :hr_admin) }
  let(:employee) { create(:employee) }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  %w[draft failed computed].each do |status|
    it "discards a #{status} run with its inputs, entries and line items, and audits it" do
      run = payroll_run!(status:)
      run.payroll_inputs.create!(employee:, lop_days: 2)
      entry = payroll_entry!(run, employee, gross: 100, lines: [ line_item("BASIC", "Basic", "earning", 100) ])

      described_class.call(actor:, run:)

      expect(PayrollRun.exists?(run.id)).to be false
      expect(PayrollInput.where(payroll_run_id: run.id)).to be_empty
      expect(PayrollLineItem.where(payroll_entry_id: entry.id)).to be_empty
      expect(AuditLogger).to have_received(:log)
        .with(action: "payroll_run.destroy", actor:, resource: run, metadata: { period: "2026-04-01" })
    end
  end

  it "refuses an approved run" do
    run = approve_run!(payroll_run!(status: "computed"))
    expect { described_class.call(actor:, run:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(PayrollRun.exists?(run.id)).to be true
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "payroll_run.destroy", resource: run))
  end

  it "refuses a computing run" do
    run = payroll_run!(status: "computing")
    expect { described_class.call(actor:, run:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(run.reload).to be_computing
  end

  it "refuses an actor without payroll.prepare" do
    run = payroll_run!
    expect { described_class.call(actor: create(:user, :finance_manager), run:) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(PayrollRun.exists?(run.id)).to be true
    expect(AuditLogger).not_to have_received(:log)
  end
end
