require "rails_helper"

RSpec.describe Api::V1::StatutoryRuleSetsController do
  let(:author) { build_stubbed(:user, name: "Asha") }
  let(:rule_set) do
    build_stubbed(:statutory_rule_set, version: 2, status: "draft", notes: "FY update", created_by: author,
                                       params: { "pf" => { "rate" => 12 } })
  end
  let(:active_rule_set) { build_stubbed(:statutory_rule_set, version: 1, status: "active", params: { "pf" => { "rate" => 10 } }) }
  let(:active_lookup) { double("active rule sets") }
  let(:relation) { chain_double([ rule_set ]) }
  let!(:user) { sign_in }

  before do
    permit_all!(scope_result: relation)
    allow(AuditLogger).to receive(:log)
    allow(StatutoryRuleSet).to receive(:active).and_return(active_lookup)
    allow(active_lookup).to receive(:find_by).with(country_code: "IN", financial_year: "2026-27").and_return(active_rule_set)
    allow(rule_set).to receive(:payroll_runs).and_return(double("runs", exists?: false))
    allow(relation).to receive(:find).with(rule_set.id.to_s).and_return(rule_set)
  end

  describe "GET #index" do
    it "renders the scoped rule sets, newest first, without params or diff" do
      get :index

      expect(controller).to have_received(:authorize).with(StatutoryRuleSet)
      expect(relation).to have_received(:includes).with(:created_by, :activated_by)
      expect(relation).to have_received(:order).with(financial_year: :desc, version: :desc)
      expect(json["data"].sole).to include(
        "id" => rule_set.id, "country_code" => "IN", "financial_year" => "2026-27", "version" => 2, "status" => "draft",
        "notes" => "FY update", "unverified" => false, "activated_at" => nil,
        "created_by" => { "id" => author.id, "name" => "Asha" }, "activated_by" => nil, "in_use" => false
      )
      expect(json["data"].sole.keys).not_to include("params", "diff_from_active")
    end
  end

  describe "GET #show" do
    it "renders the params and the diff from the active version" do
      allow(StatutoryRuleSets).to receive(:diff).with(active_rule_set.params, rule_set.params)
        .and_return([ { "path" => "pf.rate", "before" => 10, "after" => 12 } ])

      get :show, params: { id: rule_set.id }

      expect(controller).to have_received(:authorize).with(rule_set)
      expect(json).to include("params" => { "pf" => { "rate" => 12 } },
                              "diff_from_active" => [ { "path" => "pf.rate", "before" => 10, "after" => 12 } ])
    end

    it "has an empty diff when it is the active version" do
      allow(active_lookup).to receive(:find_by).and_return(rule_set)

      get :show, params: { id: rule_set.id }

      expect(json["diff_from_active"]).to eq([])
    end

    it "has an empty diff when the year has no active version" do
      allow(active_lookup).to receive(:find_by).and_return(nil)

      get :show, params: { id: rule_set.id }

      expect(json["diff_from_active"]).to eq([])
    end

    it "names who activated it, and no creator for a seeded version" do
      approver = build_stubbed(:user, name: "Ravi")
      rule_set.assign_attributes(created_by: nil, activated_by: approver, status: "active")
      allow(active_lookup).to receive(:find_by).and_return(rule_set)

      get :show, params: { id: rule_set.id }

      expect(json).to include("created_by" => nil, "activated_by" => { "id" => approver.id, "name" => "Ravi" }, "status" => "active")
    end

    it "flags unverified rules and use by payroll runs" do
      rule_set.params = { "unverified" => true }
      allow(rule_set).to receive(:payroll_runs).and_return(double("runs", exists?: true))
      allow(StatutoryRuleSets).to receive(:diff).and_return([])

      get :show, params: { id: rule_set.id }

      expect(json).to include("unverified" => true, "in_use" => true)
    end

    it "returns 404 outside the scope" do
      allow(relation).to receive(:find).with("0").and_raise(ActiveRecord::RecordNotFound)

      get :show, params: { id: 0 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET #schema" do
    it "authorizes as index and renders the JSON schema file" do
      get :schema

      expect(controller).to have_received(:authorize).with(StatutoryRuleSet, :index?)
      expect(json).to eq(JSON.parse(File.read(StatutoryRuleSet::SCHEMA_PATH)))
    end
  end

  describe "POST #create" do
    before do
      allow(StatutoryRuleSets::Save).to receive(:call).and_return(rule_set)
      allow(StatutoryRuleSets).to receive(:diff).and_return([])
    end

    it "saves a new draft through the service with permitted attributes and returns 201" do
      post :create, params: { statutory_rule_set: { financial_year: "2027-28", notes: "n", status: "active",
                                                    params: { pf: { rate: "12" } } } }

      expect(controller).to have_received(:authorize).with(StatutoryRuleSet)
      expect(StatutoryRuleSets::Save).to have_received(:call).with(
        actor: user, attributes: { "financial_year" => "2027-28", "notes" => "n", "params" => { "pf" => { "rate" => "12" } } }
      )
      expect(response).to have_http_status(:created)
      expect(json["id"]).to eq(rule_set.id)
    end

    it "omits params when none are given" do
      post :create, params: { statutory_rule_set: { financial_year: "2027-28" } }

      expect(StatutoryRuleSets::Save).to have_received(:call).with(actor: user, attributes: { "financial_year" => "2027-28" })
    end

    it "copies params and financial year from a scoped source version" do
      source = build_stubbed(:statutory_rule_set, financial_year: "2026-27", params: { "pf" => { "rate" => 10 } })
      allow(relation).to receive(:find).with(source.id.to_s).and_return(source)

      post :create, params: { copy_from_id: source.id, statutory_rule_set: { notes: "copy" } }

      expect(StatutoryRuleSets::Save).to have_received(:call).with(
        actor: user, attributes: { "notes" => "copy", "params" => { "pf" => { "rate" => 10 } }, "financial_year" => "2026-27" }
      )
    end

    it "keeps given params and year over the copied ones" do
      source = build_stubbed(:statutory_rule_set, financial_year: "2026-27")
      allow(relation).to receive(:find).with(source.id.to_s).and_return(source)

      post :create, params: { copy_from_id: source.id,
                              statutory_rule_set: { financial_year: "2027-28", params: { pf: { rate: "15" } } } }

      expect(StatutoryRuleSets::Save).to have_received(:call).with(
        actor: user, attributes: { "financial_year" => "2027-28", "params" => { "pf" => { "rate" => "15" } } }
      )
    end

    it "returns 404 when the copy source is outside the scope" do
      allow(relation).to receive(:find).with("77").and_raise(ActiveRecord::RecordNotFound)

      post :create, params: { copy_from_id: 77, statutory_rule_set: { notes: "x" } }

      expect(response).to have_http_status(:not_found)
      expect(StatutoryRuleSets::Save).not_to have_received(:call)
    end

    it "returns 422 when the service refuses" do
      allow(StatutoryRuleSets::Save).to receive(:call).and_raise(ApplicationService::Invalid, "Financial year is closed")

      post :create, params: { statutory_rule_set: { financial_year: "2020-21" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Financial year is closed")
    end

    it "returns 400 without a statutory_rule_set key" do
      post :create, params: { copy_from_id: 1 }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PATCH #update" do
    it "saves through the service with permitted attributes and renders the record" do
      allow(StatutoryRuleSets::Save).to receive(:call)
      allow(StatutoryRuleSets).to receive(:diff).and_return([])

      patch :update, params: { id: rule_set.id, statutory_rule_set: { notes: "edited", version: 9 } }

      expect(controller).to have_received(:authorize).with(rule_set)
      expect(StatutoryRuleSets::Save).to have_received(:call) do |**args|
        expect(args).to include(actor: user, rule_set:)
        expect(args[:attributes].to_h).to eq("notes" => "edited")
      end
      expect(response).to have_http_status(:ok)
    end
  end

  describe "DELETE #destroy" do
    it "destroys, audits the version and returns 204" do
      allow(rule_set).to receive(:destroy).and_return(true)

      delete :destroy, params: { id: rule_set.id }

      expect(response).to have_http_status(:no_content)
      expect(AuditLogger).to have_received(:log)
        .with(action: "statutory_rule_set.destroy", resource: rule_set, metadata: { version: 2 })
    end

    it "returns 422 with the errors when it is used by payroll runs" do
      allow(rule_set).to receive(:destroy) { with_errors(rule_set, base: "Cannot delete record because dependent payroll runs exist") && false }

      delete :destroy, params: { id: rule_set.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("base" => [ "Cannot delete record because dependent payroll runs exist" ])
      expect(AuditLogger).not_to have_received(:log)
    end

    it "returns 403 when the policy refuses" do
      forbid!(query: "destroy?")
      allow(rule_set).to receive(:destroy)

      delete :destroy, params: { id: rule_set.id }

      expect(response).to have_http_status(:forbidden)
      expect(rule_set).not_to have_received(:destroy)
    end
  end

  describe "POST #activate" do
    it "activates through the service and renders the record" do
      allow(StatutoryRuleSets::Activate).to receive(:call)
      allow(StatutoryRuleSets).to receive(:diff).and_return([])

      post :activate, params: { id: rule_set.id }

      expect(controller).to have_received(:authorize).with(rule_set)
      expect(StatutoryRuleSets::Activate).to have_received(:call).with(actor: user, rule_set:)
      expect(json["id"]).to eq(rule_set.id)
    end

    it "returns 422 when the service refuses" do
      allow(StatutoryRuleSets::Activate).to receive(:call).and_raise(ApplicationService::Invalid, "Already active")

      post :activate, params: { id: rule_set.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Already active")
    end
  end
end
