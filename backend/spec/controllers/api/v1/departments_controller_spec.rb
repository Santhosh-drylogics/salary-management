require "rails_helper"

RSpec.describe Api::V1::DepartmentsController do
  let(:department) { build_stubbed(:department, name: "Engineering", code: "ENG") }
  let(:relation) { chain_double([ department ]) }

  before do
    sign_in
    permit_all!(scope_result: relation)
    allow(AuditLogger).to receive(:log)
  end

  describe "GET #index" do
    it "renders the scoped departments ordered by id, without timestamps" do
      get :index

      expect(controller).to have_received(:authorize).with(Department)
      expect(relation).to have_received(:order).with(:id)
      expect(json).to eq("data" => [ { "id" => department.id, "name" => "Engineering", "code" => "ENG" } ])
    end
  end

  describe "GET #show" do
    it "finds the department within the policy scope" do
      allow(relation).to receive(:find).with(department.id.to_s).and_return(department)

      get :show, params: { id: department.id }

      expect(controller).to have_received(:authorize).with(department)
      expect(json).to eq("id" => department.id, "name" => "Engineering", "code" => "ENG")
    end

    it "returns 404 outside the scope" do
      allow(relation).to receive(:find).and_raise(ActiveRecord::RecordNotFound)

      get :show, params: { id: 999 }

      expect(response).to have_http_status(:not_found)
    end

    it "returns 403 when the policy refuses" do
      allow(relation).to receive(:find).and_return(department)
      forbid!

      get :show, params: { id: department.id }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST #create" do
    it "creates from permitted params only, audits and returns 201" do
      allow(Department).to receive(:create!).and_return(department)

      post :create, params: { department: { name: "Engineering", code: "ENG", id: 5 } }

      expect(Department).to have_received(:create!) { |attrs| expect(attrs.to_h).to eq("name" => "Engineering", "code" => "ENG") }
      expect(AuditLogger).to have_received(:log)
        .with(action: "department.create", resource: department, metadata: { attributes: { "name" => "Engineering", "code" => "ENG" } })
      expect(response).to have_http_status(:created)
      expect(json["code"]).to eq("ENG")
    end

    it "authorizes the class before creating" do
      forbid!(query: "create?")
      allow(Department).to receive(:create!)

      post :create, params: { department: { name: "X" } }

      expect(response).to have_http_status(:forbidden)
      expect(Department).not_to have_received(:create!)
    end

    it "returns 422 with details when validation fails" do
      allow(Department).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid.new(with_errors(Department.new, code: "has already been taken")))

      post :create, params: { department: { name: "Eng", code: "ENG" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("code" => [ "has already been taken" ])
      expect(AuditLogger).not_to have_received(:log)
    end

    it "returns 400 without a department key" do
      post :create, params: { name: "Eng" }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PATCH #update" do
    before { allow(relation).to receive(:find).with(department.id.to_s).and_return(department) }

    it "updates with permitted params and audits the saved changes without updated_at" do
      allow(department).to receive(:update!)
      allow(department).to receive(:saved_changes)
        .and_return("name" => %w[Engineering Eng], "updated_at" => [ 1.day.ago, Time.current ])

      patch :update, params: { id: department.id, department: { name: "Eng", created_at: "2020-01-01" } }

      expect(department).to have_received(:update!) { |attrs| expect(attrs.to_h).to eq("name" => "Eng") }
      expect(AuditLogger).to have_received(:log)
        .with(action: "department.update", resource: department, metadata: { changes: { "name" => %w[Engineering Eng] } })
      expect(response).to have_http_status(:ok)
    end

    it "returns 422 when the update is invalid" do
      allow(department).to receive(:update!).and_raise(ActiveRecord::RecordInvalid.new(with_errors(department, name: "can't be blank")))

      patch :update, params: { id: department.id, department: { name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("name" => [ "can't be blank" ])
    end
  end

  describe "DELETE #destroy" do
    before { allow(relation).to receive(:find).with(department.id.to_s).and_return(department) }

    it "destroys, audits and returns 204" do
      allow(department).to receive(:destroy).and_return(true)

      delete :destroy, params: { id: department.id }

      expect(response).to have_http_status(:no_content)
      expect(AuditLogger).to have_received(:log).with(action: "department.destroy", resource: department)
    end

    it "returns 422 with the errors when the department cannot be destroyed" do
      allow(department).to receive(:destroy) { with_errors(department, base: "Cannot delete record because dependent employees exist") && false }

      delete :destroy, params: { id: department.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Cannot delete", "details" => { "base" => [ "Cannot delete record because dependent employees exist" ] })
      expect(AuditLogger).not_to have_received(:log)
    end
  end
end
