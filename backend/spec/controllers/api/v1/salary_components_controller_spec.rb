require "rails_helper"

RSpec.describe Api::V1::SalaryComponentsController do
  let(:component) do
    SalaryComponent.new(id: 11, code: "BASIC", name: "Basic", kind: "earning", taxable: true, display_order: 10)
  end
  let(:relation) { chain_double([ component ]) }
  let(:in_use) { false }

  before do
    sign_in
    permit_all!(scope_result: relation)
    allow(AuditLogger).to receive(:log)
    allow(component).to receive(:structure_components).and_return(double("structure components", exists?: in_use))
  end

  describe "GET #index" do
    it "renders the scoped components in display order with their in-use flag" do
      get :index

      expect(controller).to have_received(:authorize).with(SalaryComponent)
      expect(relation).to have_received(:ordered)
      expect(json["data"].sole).to include("id" => 11, "code" => "BASIC", "kind" => "earning", "in_use" => false)
      expect(json["data"].sole.keys).not_to include("created_at", "updated_at")
    end
  end

  describe "GET #show" do
    let(:in_use) { true }

    it "renders a component used by a structure" do
      allow(relation).to receive(:find).with("11").and_return(component)

      get :show, params: { id: 11 }

      expect(controller).to have_received(:authorize).with(component)
      expect(json).to include("id" => 11, "in_use" => true)
    end

    it "returns 404 outside the scope" do
      allow(relation).to receive(:find).and_raise(ActiveRecord::RecordNotFound)

      get :show, params: { id: 404 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST #create" do
    let(:attributes) do
      { "code" => "LTA", "name" => "Leave Travel", "kind" => "earning", "taxable" => "false", "prorate_on_lop" => "true",
        "pf_wage" => "false", "esi_wage" => "true", "display_order" => "40", "active" => "true" }
    end

    it "creates from permitted params only (statutory_code cannot be set), audits and returns 201" do
      allow(SalaryComponent).to receive(:create!).and_return(component)

      post :create, params: { salary_component: attributes.merge("statutory_code" => "tds") }

      expect(SalaryComponent).to have_received(:create!) { |attrs| expect(attrs.to_h).to eq(attributes) }
      expect(AuditLogger).to have_received(:log)
        .with(action: "salary_component.create", resource: component, metadata: { attributes: })
      expect(response).to have_http_status(:created)
    end

    it "returns 403 without creating when the policy refuses" do
      forbid!(query: "create?")
      allow(SalaryComponent).to receive(:create!)

      post :create, params: { salary_component: attributes }

      expect(response).to have_http_status(:forbidden)
      expect(SalaryComponent).not_to have_received(:create!)
    end

    it "returns 422 when validation fails" do
      allow(SalaryComponent).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid.new(with_errors(SalaryComponent.new, code: "is invalid")))

      post :create, params: { salary_component: { code: "1" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("code" => [ "is invalid" ])
    end
  end

  describe "PATCH #update" do
    before { allow(relation).to receive(:find).with("11").and_return(component) }

    it "updates with permitted params and audits the saved changes without updated_at" do
      allow(component).to receive(:update!)
      allow(component).to receive(:saved_changes).and_return("name" => %w[Basic Base], "updated_at" => [ 1, 2 ])

      patch :update, params: { id: 11, salary_component: { name: "Base", statutory_code: "pt" } }

      expect(component).to have_received(:update!) { |attrs| expect(attrs.to_h).to eq("name" => "Base") }
      expect(AuditLogger).to have_received(:log)
        .with(action: "salary_component.update", resource: component, metadata: { changes: { "name" => %w[Basic Base] } })
      expect(response).to have_http_status(:ok)
    end
  end

  describe "DELETE #destroy" do
    before { allow(relation).to receive(:find).with("11").and_return(component) }

    it "destroys, audits and returns 204" do
      allow(component).to receive(:destroy).and_return(true)

      delete :destroy, params: { id: 11 }

      expect(response).to have_http_status(:no_content)
      expect(AuditLogger).to have_received(:log).with(action: "salary_component.destroy", resource: component)
    end

    it "refuses to delete a statutory component without trying" do
      component.statutory_code = "tds"
      allow(component).to receive(:destroy)

      delete :destroy, params: { id: 11 }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Cannot delete", "details" => { "base" => [ "statutory components can't be deleted" ] })
      expect(component).not_to have_received(:destroy)
      expect(AuditLogger).not_to have_received(:log)
    end

    it "returns 422 with the errors when the component is in use" do
      allow(component).to receive(:destroy) { with_errors(component, base: "Cannot delete record because dependent structure components exist") && false }

      delete :destroy, params: { id: 11 }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("base" => [ "Cannot delete record because dependent structure components exist" ])
      expect(AuditLogger).not_to have_received(:log)
    end
  end
end
