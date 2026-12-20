require "rails_helper"

RSpec.describe StatutoryRuleSets::Activate do
  let(:actor) { create(:user, :hr_admin) }
  let(:params) { PayrollFixtures.rules_params }
  let(:draft) { create(:statutory_rule_set, version: 2, status: "draft", params: params.merge("unverified" => false)) }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "activates the draft, retires the active version and audits the parameter changes" do
    previous = create(:statutory_rule_set, version: 1, status: "active")
    other_year = create(:statutory_rule_set, financial_year: "2025-26", status: "active")

    freeze_time do
      expect(described_class.call(actor:, rule_set: draft)).to eq(draft)
      expect(draft.reload).to have_attributes(status: "active", activated_by: actor, activated_at: Time.current)
    end
    expect(previous.reload).to be_retired
    expect(other_year.reload).to be_active
    expect(AuditLogger).to have_received(:log).with(
      action: "statutory_rule_set.activate", actor:, resource: draft,
      metadata: { financial_year: "2026-27", version: 2, retired_version: 1,
                  changes: [ { path: "/unverified", from: true, to: false } ] }
    )
  end

  it "activates the first version of a year, diffing against nothing" do
    described_class.call(actor:, rule_set: draft)
    expect(draft.reload).to be_active
    expect(AuditLogger).to have_received(:log).with(hash_including(metadata: hash_including(retired_version: nil))) do |**args|
      expect(args[:metadata][:changes]).to include(path: "/unverified", from: nil, to: false)
    end
  end

  it "refuses to activate a rule set that is not a draft" do
    active = create(:statutory_rule_set, status: "active")
    expect { described_class.call(actor:, rule_set: active) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "statutory_rule_set.activate", resource: active))
  end

  it "denies an actor without statutory_settings.manage" do
    expect { described_class.call(actor: create(:user, :finance_manager), rule_set: draft) }.to raise_error(Pundit::NotAuthorizedError)
    expect(draft.reload).to be_draft
  end

  it "keeps the previous version active when activation fails" do
    previous = create(:statutory_rule_set, version: 1, status: "active")
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, rule_set: draft) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(previous.reload).to be_active
    expect(StatutoryRuleSet.find(draft.id)).to be_draft
  end
end
