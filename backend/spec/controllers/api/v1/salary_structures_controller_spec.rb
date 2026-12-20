require "rails_helper"

RSpec.describe Api::V1::SalaryStructuresController, type: :controller do
  let!(:user) { sign_in }
  let(:record) { instance_double(SalaryStructure, id: 8, errors: ActiveModel::Errors.new(SalaryStructure.new)) }
  let(:structures) { fake_relation([ record ], name: "structures", found: record) }
  let(:payload) do
    { name: "IN standard", country_code: "IN", description: "d", active: "true", ctc_includes_employer_contributions: "false",
      version: "99", components: [ { salary_component_id: "1", calc_type: "percent_of_ctc", value: "40", base_component_id: "", x: "y" } ] }
  end
  let(:expected_attributes) do
    { "name" => "IN standard", "country_code" => "IN", "description" => "d", "active" => "true",
      "ctc_includes_employer_contributions" => "false",
      "components" => [ { "salary_component_id" => "1", "calc_type" => "percent_of_ctc", "value" => "40", "base_component_id" => "" } ] }
  end

  before do
    permit_all!
    scope_returns(SalaryStructure, structures)
    stub_serializer(SalaryStructureSerializer, record, { "id" => 8 })
  end

  describe "GET #index" do
    it "lists every structure in scope, ordered" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ { "id" => 8 } ])
      expect(structures).to have_received(:order).with(:country_code, :name, version: :desc)
      expect(structures).not_to have_received(:where)
      expect(controller).to have_received(:authorize).with(SalaryStructure)
    end

    it "lists only active structures when asked" do
      get :index, params: { active: "true" }

      expect(structures).to have_received(:where).with(active: true)
    end
  end

  describe "GET #show" do
    it "renders the structure" do
      get :show, params: { id: 8 }

      expect(json).to eq("id" => 8)
      expect(structures).to have_received(:find).with("8")
      expect(controller).to have_received(:authorize).with(record)
    end
  end

  describe "POST #create" do
    it "saves the permitted attributes and returns 201" do
      allow(SalaryStructures::Save).to receive(:call).and_return(record)

      post :create, params: { salary_structure: payload }

      expect(response).to have_http_status(:created)
      expect(json).to eq("id" => 8)
      expect(controller).to have_received(:authorize).with(SalaryStructure)
      expect(SalaryStructures::Save).to have_received(:call) do |actor:, attributes:|
        expect(actor).to eq(user)
        expect(attributes.to_h).to eq(expected_attributes)
      end
    end

    it "is a 400 without a salary_structure payload" do
      post :create, params: { name: "x" }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PATCH #update" do
    it "returns 200 when the structure was edited in place" do
      allow(SalaryStructures::Save).to receive(:call).and_return(record)

      patch :update, params: { id: 8, salary_structure: payload }

      expect(response).to have_http_status(:ok)
      expect(SalaryStructures::Save).to have_received(:call) do |actor:, structure:, attributes:|
        expect([ actor, structure ]).to eq([ user, record ])
        expect(attributes.to_h).to eq(expected_attributes)
      end
    end

    it "returns 201 with the new version when the structure was in use" do
      version = instance_double(SalaryStructure, id: 9)
      stub_serializer(SalaryStructureSerializer, version, { "id" => 9 })
      allow(SalaryStructures::Save).to receive(:call).and_return(version)

      patch :update, params: { id: 8, salary_structure: payload }

      expect(response).to have_http_status(:created)
      expect(json).to eq("id" => 9)
    end
  end

  describe "DELETE #destroy" do
    before { allow(AuditLogger).to receive(:log) }

    it "deletes and audits an unused structure" do
      allow(record).to receive(:destroy).and_return(record)

      delete :destroy, params: { id: 8 }

      expect(response).to have_http_status(:no_content)
      expect(AuditLogger).to have_received(:log).with(action: "salary_structure.destroy", resource: record)
    end

    it "is a 422 when the structure is in use" do
      allow(record).to receive(:destroy) { record.errors.add(:base, "is used by compensations") && false }

      delete :destroy, params: { id: 8 }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Cannot delete", "details" => { "base" => [ "is used by compensations" ] })
      expect(AuditLogger).not_to have_received(:log)
    end
  end

  describe "POST #preview" do
    let(:components) { double("structure_components", build: nil) }
    let(:draft) { instance_double(SalaryStructure, structure_components: components, valid?: true) }
    let(:statement) { instance_double(Payroll::AnnualStatement) }

    before do
      allow(SalaryStructure).to receive(:new).and_return(draft)
      allow(Breakdowns::Statement).to receive(:call).and_return(statement)
      stub_serializer(StatementSerializer, statement, { "annual_ctc" => "100.0" })
    end

    def preview(structure: payload, **extra)
      post :preview, params: { salary_structure: structure, annual_ctc: "1000000", **extra }
    end

    it "builds an unsaved structure and renders its breakdown for the sample CTC" do
      preview(structure: payload.merge(components: [ payload[:components].first, { salary_component_id: "2", calc_type: "remainder",
                                                                                   base_component_id: "1" } ]))

      expect(response).to have_http_status(:ok)
      expect(json).to eq("annual_ctc" => "100.0")
      expect(controller).to have_received(:authorize).with(SalaryStructure, :preview?)
      expect(SalaryStructure).to have_received(:new)
        .with(name: "IN standard", country_code: "IN", ctc_includes_employer_contributions: "false")
      expect(components).to have_received(:build)
        .with(salary_component_id: "1", calc_type: "percent_of_ctc", value: "40", base_component_id: nil, position: 0)
      expect(components).to have_received(:build)
        .with(salary_component_id: "2", calc_type: "remainder", value: 0, base_component_id: "1", position: 1)
      expect(Breakdowns::Statement).to have_received(:call) do |employee:, annual_ctc:, structure:|
        expect([ annual_ctc, structure ]).to eq([ BigDecimal("1000000"), draft ])
        expect(employee).to be_new_record
        expect([ employee.work_state, employee.tax_regime, employee.pf_opted_out ]).to eq([ nil, "new", false ])
      end
    end

    it "names an untitled draft 'Preview' and passes the employee's state and regime" do
      preview(structure: { country_code: "IN", components: [] }, work_state: "KA", tax_regime: "old")

      expect(SalaryStructure).to have_received(:new).with(country_code: "IN", name: "Preview")
      expect(components).not_to have_received(:build)
      expect(Breakdowns::Statement).to have_received(:call) do |employee:, **|
        expect([ employee.work_state, employee.tax_regime ]).to eq(%w[KA old])
      end
    end

    it "is a 422 with the rule errors when the draft is invalid" do
      errors = ActiveModel::Errors.new(SalaryStructure.new)
      errors.add(:structure_components, "need a remainder component")
      allow(draft).to receive_messages(valid?: false, errors:)

      preview

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Validation failed", "details" => { "structure_components" => [ "need a remainder component" ] })
      expect(Breakdowns::Statement).not_to have_received(:call)
    end

    it "is a 400 when annual_ctc is not a number" do
      preview(annual_ctc: "a lot")

      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "annual_ctc must be a number")
    end

    it "is a 400 without annual_ctc" do
      post :preview, params: { salary_structure: payload }

      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to include("annual_ctc")
    end
  end
end
