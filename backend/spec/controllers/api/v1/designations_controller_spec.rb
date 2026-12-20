require "rails_helper"

RSpec.describe Api::V1::DesignationsController do
  let(:designation) { build_stubbed(:designation, name: "Engineer", level: 2) }
  let(:relation) { chain_double([ designation ]) }

  before do
    sign_in
    permit_all!(scope_result: relation)
    allow(AuditLogger).to receive(:log)
  end

  describe "GET #index" do
    it "renders the scoped designations ordered by id, without timestamps" do
      get :index

      expect(controller).to have_received(:authorize).with(Designation)
      expect(relation).to have_received(:order).with(:id)
      expect(json["data"].sole).to include("id" => designation.id, "name" => "Engineer", "level" => 2,
                                           "department_id" => designation.department_id)
      expect(json["data"].sole.keys).not_to include("created_at", "updated_at")
    end
  end

  describe "GET #show" do
    it "finds the designation within the policy scope" do
      allow(relation).to receive(:find).with(designation.id.to_s).and_return(designation)

      get :show, params: { id: designation.id }

      expect(controller).to have_received(:authorize).with(designation)
      expect(json).to include("id" => designation.id, "name" => "Engineer")
    end

    it "returns 404 outside the scope" do
      allow(relation).to receive(:find).and_raise(ActiveRecord::RecordNotFound)

      get :show, params: { id: 999 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST #create" do
    let(:attributes) { { "name" => "Lead", "department_id" => "3", "level" => "4", "description" => "Leads", "active" => "true" } }

    it "creates from permitted params only, audits and returns 201" do
      allow(Designation).to receive(:create!).and_return(designation)

      post :create, params: { designation: attributes.merge("id" => "9") }

      expect(Designation).to have_received(:create!) { |attrs| expect(attrs.to_h).to eq(attributes) }
      expect(AuditLogger).to have_received(:log)
        .with(action: "designation.create", resource: designation, metadata: { attributes: })
      expect(response).to have_http_status(:created)
    end

    it "returns 403 without creating when the policy refuses" do
      forbid!(query: "create?")
      allow(Designation).to receive(:create!)

      post :create, params: { designation: attributes }

      expect(response).to have_http_status(:forbidden)
      expect(Designation).not_to have_received(:create!)
    end

    it "returns 422 when validation fails" do
      allow(Designation).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid.new(with_errors(Designation.new, name: "can't be blank")))

      post :create, params: { designation: { name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("name" => [ "can't be blank" ])
    end

    it "returns 400 without a designation key" do
      post :create, params: { name: "Lead" }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PATCH #update" do
    before { allow(relation).to receive(:find).with(designation.id.to_s).and_return(designation) }

    it "updates with permitted params and audits the saved changes without updated_at" do
      allow(designation).to receive(:update!)
      allow(designation).to receive(:saved_changes).and_return("level" => [ 2, 3 ], "updated_at" => [ 1.day.ago, Time.current ])

      patch :update, params: { id: designation.id, designation: { level: "3", code: "nope" } }

      expect(designation).to have_received(:update!) { |attrs| expect(attrs.to_h).to eq("level" => "3") }
      expect(AuditLogger).to have_received(:log)
        .with(action: "designation.update", resource: designation, metadata: { changes: { "level" => [ 2, 3 ] } })
      expect(response).to have_http_status(:ok)
    end
  end

  describe "DELETE #destroy" do
    before { allow(relation).to receive(:find).with(designation.id.to_s).and_return(designation) }

    it "destroys, audits and returns 204" do
      allow(designation).to receive(:destroy).and_return(true)

      delete :destroy, params: { id: designation.id }

      expect(response).to have_http_status(:no_content)
      expect(AuditLogger).to have_received(:log).with(action: "designation.destroy", resource: designation)
    end

    it "returns 422 with the errors when the designation cannot be destroyed" do
      allow(designation).to receive(:destroy) { with_errors(designation, base: "in use") && false }

      delete :destroy, params: { id: designation.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Cannot delete", "details" => { "base" => [ "in use" ] })
      expect(AuditLogger).not_to have_received(:log)
    end
  end
end
