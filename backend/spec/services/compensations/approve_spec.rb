require "rails_helper"

RSpec.describe Compensations::Approve do
  include_context "payroll setup"

  let(:employee) { create(:employee, country_code: "IN") }
  let(:maker) { create(:user, :hr_manager, countries: [ "IN" ]) }
  let(:checker) { create(:user, :hr_manager, countries: [ "IN" ]) }
  let!(:compensation) { create(:compensation, employee:, created_by: maker, annual_ctc: 900_000, effective_from: Date.new(2026, 5, 1)) }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "approves a pending proposal and audits it" do
    freeze_time do
      expect(described_class.call(actor: checker, compensation:)).to eq(compensation)
      expect(compensation.reload).to have_attributes(status: "approved", approved_by: checker, approved_at: Time.current)
    end
    expect(AuditLogger).to have_received(:log).with(
      action: "compensation.approve", actor: checker, resource: compensation,
      metadata: { annual_ctc: "900000.0", currency: "INR", effective_from: "2026-05-01", created_by_id: maker.id }
    )
  end

  it "denies self-approval" do
    expect { described_class.call(actor: maker, compensation:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(compensation.reload).to be_pending
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "compensation.approve", actor: maker, resource: compensation))
  end

  it "denies an actor without salaries.approve" do
    executive = create(:user, :hr_executive, countries: [ "IN" ])
    expect { described_class.call(actor: executive, compensation:) }.to raise_error(Pundit::NotAuthorizedError)
    expect(compensation.reload).to be_pending
  end

  it "re-checks after locking, so a proposal approved concurrently is not approved twice" do
    other = create(:user)
    Compensation.where(id: compensation.id).update_all(status: "approved", approved_by_id: other.id)
    expect(compensation).to be_pending # stale copy passes the first check

    expect { described_class.call(actor: checker, compensation:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(compensation.reload.approved_by).to eq(other)
    expect(AuditLogger).to have_received(:denied).once
    expect(AuditLogger).not_to have_received(:log)
  end

  it "rolls the approval back when the audit entry can't be written" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor: checker, compensation:) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Compensation.find(compensation.id)).to be_pending
  end
end
