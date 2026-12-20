require "rails_helper"

RSpec.describe Compensations::Update do
  include_context "payroll setup"

  let(:employee) { create(:employee, country_code: "IN") }
  let(:actor) { create(:user, :hr_manager, countries: [ "IN" ]) }
  let!(:compensation) { create(:compensation, employee:, annual_ctc: 600_000, effective_from: Date.new(2026, 4, 1)) }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "updates the editable fields and audits before and after" do
    described_class.call(actor:, compensation:, attributes: { "annual_ctc" => 700_000, "effective_from" => "2026-06-01" })

    expect(compensation.reload).to have_attributes(annual_ctc: 700_000, effective_from: Date.new(2026, 6, 1))
    expect(AuditLogger).to have_received(:log).with(
      action: "compensation.update", actor:, resource: compensation,
      metadata: {
        before: { "annual_ctc" => "600000.0", "currency" => "INR", "effective_from" => "2026-04-01", "salary_structure_id" => structure.id.to_s },
        after: { "annual_ctc" => "700000.0", "currency" => "INR", "effective_from" => "2026-06-01", "salary_structure_id" => structure.id.to_s }
      }
    )
  end

  it "denies changes to fields outside the editable list and audits which ones" do
    expect { described_class.call(actor:, compensation:, attributes: { status: "approved", annual_ctc: 1 }) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError, "cannot change status")
    expect(compensation.reload).to have_attributes(status: "pending", annual_ctc: 600_000)
    expect(AuditLogger).to have_received(:denied).with(
      action: "compensation.update", actor:, resource: compensation,
      metadata: { forbidden_attributes: [ "status" ], source: described_class.name }
    )
  end

  it "denies editing an approved compensation" do
    approved = create(:compensation, :approved, employee:)
    expect { described_class.call(actor:, compensation: approved, attributes: { annual_ctc: 1 }) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
  end

  it "rolls back when the new CTC doesn't fit the structure" do
    allow(Compensations).to receive(:check_structure_fits!).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, compensation:, attributes: { annual_ctc: 10 }) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Compensation.find(compensation.id).annual_ctc).to eq(600_000)
    expect(AuditLogger).not_to have_received(:log)
  end

  it "rejects invalid values" do
    expect { described_class.call(actor:, compensation:, attributes: { currency: "rupees" }) }
      .to raise_error(ActiveRecord::RecordInvalid, /Currency/)
  end

  it "rolls back the change when the audit entry can't be written" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, compensation:, attributes: { annual_ctc: 650_000 }) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Compensation.find(compensation.id).annual_ctc).to eq(600_000)
  end
end
