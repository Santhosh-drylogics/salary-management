require "rails_helper"

RSpec.describe Compensations::Create do
  include_context "payroll setup"

  let(:eng) { create(:department) }
  let(:employee) { create(:employee, department: eng, country_code: "IN") }
  let(:actor) { create(:user, :hr_manager, countries: [ "IN" ]) }
  let(:attributes) { { annual_ctc: 1_200_000, effective_from: Date.new(2026, 5, 1), salary_structure_id: structure.id } }

  before { allow(AuditLogger).to receive(:log) }

  it "creates a pending proposal by the actor and audits it" do
    compensation = described_class.call(actor:, employee:, attributes:)

    expect(compensation).to be_persisted
    expect(compensation).to have_attributes(status: "pending", created_by: actor, currency: "INR", annual_ctc: 1_200_000,
                                            salary_structure: structure, approved_by: nil)
    expect(AuditLogger).to have_received(:log).with(
      action: "compensation.create", actor:, resource: compensation,
      metadata: { employee_id: employee.id, annual_ctc: "1200000.0", currency: "INR", effective_from: "2026-05-01",
                  salary_structure_id: structure.id }
    )
  end

  it "ignores attributes outside the proposal fields (status, approver) and accepts string keys" do
    other = create(:user)
    compensation = described_class.call(actor:, employee:, attributes: attributes.stringify_keys
                                                                         .merge("status" => "approved", "approved_by_id" => other.id))
    expect(compensation).to have_attributes(status: "pending", approved_by_id: nil)
  end

  it "defaults the currency to USD outside India and keeps an explicit currency" do
    us = create(:employee, country_code: "US")
    us_actor = create(:user, :hr_manager, countries: [ "US" ])
    expect(described_class.call(actor: us_actor, employee: us, attributes: { annual_ctc: 100_000, effective_from: Date.new(2026, 5, 1) }).currency)
      .to eq("USD")
    expect(described_class.call(actor: us_actor, employee: us, attributes: { annual_ctc: 1, currency: "EUR", effective_from: Date.new(2026, 5, 1) }).currency)
      .to eq("EUR")
  end

  it "denies an actor without salaries.create and saves nothing" do
    finance = create(:user, :finance_manager)
    allow(AuditLogger).to receive(:denied)
    expect { described_class.call(actor: finance, employee:, attributes:) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(Compensation, :count)
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "compensation.create", actor: finance, resource: nil))
  end

  it "denies an actor whose scope does not cover the employee" do
    scoped = create(:user, :hr_manager, countries: [ "US" ])
    allow(AuditLogger).to receive(:denied)
    expect { described_class.call(actor: scoped, employee:, attributes:) }.to raise_error(Pundit::NotAuthorizedError)
  end

  it "refuses a CTC the structure can't produce, before saving" do
    allow(Compensations).to receive(:check_structure_fits!).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, employee:, attributes:) }
      .to raise_error(ActiveRecord::RecordInvalid).and not_change(Compensation, :count)
    expect(AuditLogger).not_to have_received(:log)
  end

  it "raises validation errors for an invalid proposal" do
    expect { described_class.call(actor:, employee:, attributes: attributes.merge(effective_from: nil)) }
      .to raise_error(ActiveRecord::RecordInvalid, /Effective from/)
  end

  it "rolls the record back when the audit entry can't be written" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, employee:, attributes:) }
      .to raise_error(ActiveRecord::RecordInvalid).and not_change(Compensation, :count)
  end
end
