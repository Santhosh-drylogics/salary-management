require "rails_helper"

RSpec.describe StatutoryRuleSets::Save do
  let(:actor) { create(:user, :hr_admin) }
  let(:params) { PayrollFixtures.rules_params }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  context "without a rule set" do
    it "creates the next draft version for the financial year and audits the full params as changes" do
      create(:statutory_rule_set, financial_year: "2026-27", version: 3, status: "active")
      create(:statutory_rule_set, financial_year: "2027-28", version: 9)

      rule_set = described_class.call(actor:, attributes: { "financial_year" => "2026-27", "params" => params, "notes" => "Budget",
                                                            "status" => "active", "version" => 1 })
      expect(rule_set).to be_persisted
      expect(rule_set).to have_attributes(country_code: "IN", financial_year: "2026-27", version: 4, status: "draft",
                                          created_by: actor, notes: "Budget")
      expect(AuditLogger).to have_received(:log).with(
        action: "statutory_rule_set.create", actor:, resource: rule_set,
        metadata: { financial_year: "2026-27", version: 4, changes: StatutoryRuleSets.diff({}, rule_set.params) }
      )
    end

    it "starts at version 1 for a new year" do
      expect(described_class.call(actor:, attributes: { financial_year: "2030-31", params: }).version).to eq(1)
    end

    it "needs a financial year" do
      expect { described_class.call(actor:, attributes: { params: }) }.to raise_error(KeyError)
    end

    it "rejects params that don't match the schema" do
      expect { described_class.call(actor:, attributes: { financial_year: "2026-27", params: { "pf" => "nope" } }) }
        .to raise_error(ActiveRecord::RecordInvalid, /Params/).and not_change(StatutoryRuleSet, :count)
      expect(AuditLogger).not_to have_received(:log)
    end

    it "denies an actor without statutory_settings.manage" do
      expect { described_class.call(actor: create(:user, :hr_manager), attributes: { financial_year: "2026-27", params: }) }
        .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(StatutoryRuleSet, :count)
      expect(AuditLogger).to have_received(:denied).with(hash_including(action: "statutory_rule_set.save", resource: nil,
                                                                        metadata: { query: "create?", source: described_class.name }))
    end
  end

  context "with a draft" do
    let!(:draft) { create(:statutory_rule_set, version: 2, notes: nil) }

    it "edits params and notes only, auditing what changed" do
      changed = params.deep_dup.tap { |p| p["unverified"] = false }
      described_class.call(actor:, rule_set: draft, attributes: { params: changed, notes: "Signed off", financial_year: "1999-00" })
      expect(draft.reload).to have_attributes(financial_year: "2026-27", version: 2, notes: "Signed off")
      expect(draft.params["unverified"]).to be false
      expect(AuditLogger).to have_received(:log).with(
        action: "statutory_rule_set.update", actor:, resource: draft,
        metadata: { financial_year: "2026-27", version: 2, changes: [ { path: "/unverified", from: true, to: false } ] }
      )
    end

    it "denies editing an active rule set" do
      active = create(:statutory_rule_set, status: "active")
      expect { described_class.call(actor:, rule_set: active, attributes: { notes: "x" }) }
        .to raise_error(ApplicationService::AuditedNotAuthorizedError)
      expect(AuditLogger).to have_received(:denied).with(hash_including(resource: active, metadata: hash_including(query: "update?")))
    end
  end
end
