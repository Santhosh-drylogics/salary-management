require "rails_helper"

RSpec.describe "Compensation services enforce authorization themselves" do
  include_context "org fixture"
  include_context "payroll setup"

  let(:compensation) { create(:compensation, employee: eng_in, annual_ctc: 600_000) }

  it "Compensations::Create denies an unauthorized actor" do
    actor = create(:user, :finance_manager)
    expect {
      Compensations::Create.call(actor:, employee: eng_in,
                                 attributes: { annual_ctc: 1, effective_from: Date.current, salary_structure_id: structure.id })
    }.to raise_error(Pundit::NotAuthorizedError).and not_change(Compensation, :count)
  end

  it "Compensations::Update denies an out-of-scope actor even when called directly" do
    actor = create(:user, :hr_manager, departments: [ fin ])
    expect { Compensations::Update.call(actor:, compensation:, attributes: { annual_ctc: 1 }) }
      .to raise_error(Pundit::NotAuthorizedError)
    expect(compensation.reload.annual_ctc).to eq(600_000)
    expect(AuditLog.denied.where(user: actor, action: "compensation.update")).to exist
  end

  it "Compensations::Approve denies self-approval" do
    actor = create(:user, :hr_manager, departments: [ eng ])
    own = create(:compensation, employee: eng_in, created_by: actor)
    expect { Compensations::Approve.call(actor:, compensation: own) }.to raise_error(Pundit::NotAuthorizedError)
    expect(own.reload).to be_pending
  end

  it "Compensations::Update allows an authorized actor and audits before/after" do
    actor = create(:user, :hr_manager, countries: [ "IN" ])
    Compensations::Update.call(actor:, compensation:, attributes: { annual_ctc: 700_000 })
    expect(compensation.reload.annual_ctc).to eq(700_000)
    log = AuditLog.allowed.find_by!(action: "compensation.update", resource_id: compensation.id)
    expect(log.metadata["before"]["annual_ctc"]).to eq("600000.0")
  end

  it "rejects a CTC the structure can't produce (fixed components exceed it)" do
    actor = create(:user, :hr_manager, countries: [ "IN" ])
    expect {
      Compensations::Create.call(actor:, employee: eng_in,
                                 attributes: { annual_ctc: 10_000, effective_from: Date.new(2026, 5, 1), salary_structure_id: structure.id })
    }.to raise_error(ActiveRecord::RecordInvalid, /exceed it/)
  end
end
