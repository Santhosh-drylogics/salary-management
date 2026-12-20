require "rails_helper"

RSpec.describe Api::V1::AuditLogsController do
  describe "GET #index" do
    let(:actor) { build_stubbed(:user, name: "Asha", email: "asha@example.com") }
    let(:logs) do
      [
        AuditLog.new(id: 2, action: "user.update", outcome: "allowed", resource_type: "User", resource_id: 9,
                     metadata: { "changes" => [ "name" ] }, ip_address: "10.0.0.1", user: actor),
        AuditLog.new(id: 1, action: "session.create", outcome: "denied", metadata: {})
      ]
    end
    let(:relation) { chain_double(logs, count: 120) }

    before do
      sign_in
      permit_all!(scope_result: relation)
    end

    it "scopes, authorizes and orders newest first" do
      get :index

      expect(controller).to have_received(:policy_scope).with(AuditLog)
      expect(controller).to have_received(:authorize).with(AuditLog)
      expect(relation).to have_received(:includes).with(:user)
      expect(relation).to have_received(:order).with(created_at: :desc, id: :desc)
      expect(relation).not_to have_received(:where)
    end

    it "serializes each log with its user" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(json["data"].first).to include(
        "id" => 2, "action" => "user.update", "outcome" => "allowed", "resource_type" => "User", "resource_id" => 9,
        "metadata" => { "changes" => [ "name" ] }, "ip_address" => "10.0.0.1",
        "user" => { "id" => actor.id, "name" => "Asha", "email" => "asha@example.com" }
      )
      expect(json["data"].first.keys).not_to include("user_id", "updated_at")
      expect(json["data"].last["user"]).to be_nil
    end

    it "pages with defaults of page 1 and 50 per page" do
      get :index

      expect(relation).to have_received(:offset).with(0)
      expect(relation).to have_received(:limit).with(50)
      expect(json["meta"]).to eq("page" => 1, "per_page" => 50, "total" => 120)
    end

    it "offsets by the requested page" do
      get :index, params: { page: "3", per_page: "20" }

      expect(relation).to have_received(:offset).with(40)
      expect(relation).to have_received(:limit).with(20)
      expect(json["meta"]).to include("page" => 3, "per_page" => 20)
    end

    it "clamps the page to at least 1 and per_page to 1..100" do
      get :index, params: { page: "-2", per_page: "500" }
      expect(json["meta"]).to include("page" => 1, "per_page" => 100)

      get :index, params: { per_page: "0" }
      expect(json["meta"]).to include("per_page" => 1)
    end

    it "filters by outcome, action and user" do
      get :index, params: { outcome: "denied", action_name: "user.update", user_id: "7" }

      expect(relation).to have_received(:where).with(outcome: "denied")
      expect(relation).to have_received(:where).with(action: "user.update")
      expect(relation).to have_received(:where).with(user_id: "7")
    end

    it "ignores blank filters" do
      get :index, params: { outcome: "", action_name: "", user_id: "" }

      expect(relation).not_to have_received(:where)
    end

    it "returns 403 when the policy refuses" do
      forbid!(query: "index?")

      get :index

      expect(response).to have_http_status(:forbidden)
    end
  end
end
