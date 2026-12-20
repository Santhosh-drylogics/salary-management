require "rails_helper"

RSpec.describe Compensations::Destroy do
  include_context "payroll setup"

  let(:employee) { create(:employee, country_code: "IN") }
  let(:actor) { create(:user, :hr_manager, countries: [ "IN" ]) }
  let!(:compensation) { create(:compensation, employee:, annual_ctc: 750_000) }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "withdraws a pending proposal and audits it" do
    expect { described_class.call(actor:, compensation:) }.to change(Compensation, :count).by(-1)
    expect(compensation).to be_destroyed
    expect(AuditLogger).to have_received(:log).with(action: "compensation.destroy", actor:, resource: compensation,
                                                    metadata: { annual_ctc: "750000.0", employee_id: employee.id })
  end

  it "refuses to delete approved history" do
    approved = create(:compensation, :approved, employee:)
    expect { described_class.call(actor:, compensation: approved) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(Compensation, :count)
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "compensation.destroy", resource: approved,
                                                                      metadata: { query: "destroy?", source: described_class.name }))
  end

  it "denies an actor outside the employee's scope" do
    outsider = create(:user, :hr_manager, countries: [ "US" ])
    expect { described_class.call(actor: outsider, compensation:) }.to raise_error(Pundit::NotAuthorizedError)
    expect(Compensation.exists?(compensation.id)).to be true
  end
end
