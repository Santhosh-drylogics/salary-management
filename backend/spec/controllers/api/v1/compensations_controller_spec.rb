require "rails_helper"

RSpec.describe Api::V1::CompensationsController, type: :controller do
  let!(:user) { sign_in }
  let(:employee) { build_stubbed(:employee, employee_code: "E 001") }
  let(:compensation) { build_stubbed(:compensation, employee:, salary_structure: nil, created_by: user) }
  let(:compensations) { fake_relation([ compensation ], name: "compensations", found: compensation) }
  let(:employees) { fake_relation([ employee ], name: "employees", found: employee) }

  before do
    permit_all!
    scope_returns(Employee, employees)
    scope_returns(Compensation, compensations)
    stub_serializer(CompensationSerializer, compensation, { "id" => compensation.id })
  end

  describe "GET #index" do
    it "lists the employee's compensations from the policy scope, newest first" do
      get :index, params: { employee_id: employee.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ { "id" => compensation.id } ])
      expect(employees).to have_received(:find).with(employee.id.to_s)
      expect(compensations).to have_received(:where).with(employee:)
      expect(compensations).to have_received(:order).with(effective_from: :desc, id: :desc)
      expect(controller).to have_received(:authorize).with(Compensation)
    end

    it "is a 404 when the employee is outside the viewer's scope" do
      allow(employees).to receive(:find) { not_found! }

      get :index, params: { employee_id: 999 }

      expect(response).to have_http_status(:not_found)
      expect(json).to eq("error" => "Not found")
    end

    it "is a 401 without a live session" do
      allow(Session).to receive(:find_live).and_return(nil)

      get :index, params: { employee_id: employee.id }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "GET #show" do
    it "renders the compensation found through the policy scope" do
      get :show, params: { id: compensation.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => compensation.id)
      expect(compensations).to have_received(:includes).with(:employee, :salary_structure)
      expect(compensations).to have_received(:find).with(compensation.id.to_s)
      expect(controller).to have_received(:authorize).with(compensation)
    end

    it "is a 403, audited, when the policy refuses" do
      forbid!

      get :show, params: { id: compensation.id }

      expect(response).to have_http_status(:forbidden)
      expect(AuditLogger).to have_received(:denied).with(hash_including(action: "compensations.show", actor: user))
    end
  end

  describe "POST #create" do
    let(:params) do
      { employee_id: employee.id,
        compensation: { annual_ctc: "1500000", currency: "INR", effective_from: "2026-04-01", salary_structure_id: "3",
                        status: "approved", approved_by_id: "9" } }
    end

    it "passes only the permitted attributes to the service and returns 201" do
      allow(Compensations::Create).to receive(:call).and_return(compensation)

      post :create, params: params

      expect(response).to have_http_status(:created)
      expect(json).to eq("id" => compensation.id)
      expect(controller).to have_received(:authorize).with(Compensation, :new?)
      expect(Compensations::Create).to have_received(:call) do |actor:, employee:, attributes:|
        expect([ actor, employee ]).to eq([ user, self.employee ])
        expect(attributes.to_h).to eq("annual_ctc" => "1500000", "currency" => "INR", "effective_from" => "2026-04-01",
                                      "salary_structure_id" => "3")
      end
    end

    it "is a 400 without a compensation payload" do
      post :create, params: { employee_id: employee.id }

      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to include("compensation")
    end

    it "is a 422 when the service rejects the change" do
      allow(Compensations::Create).to receive(:call).and_raise(ApplicationService::Invalid, "overlaps an approved one")

      post :create, params: params

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "overlaps an approved one")
    end
  end

  describe "PATCH #update" do
    it "forwards the requested keys (including status) so the service can reject them" do
      allow(Compensations::Update).to receive(:call)

      patch :update, params: { id: compensation.id, compensation: { annual_ctc: "1", status: "approved", foo: "bar" } }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => compensation.id)
      expect(Compensations::Update).to have_received(:call) do |actor:, compensation:, attributes:|
        expect([ actor, compensation ]).to eq([ user, self.compensation ])
        expect(attributes.to_h).to eq("annual_ctc" => "1", "status" => "approved")
      end
    end

    it "is a 422 with the record's errors when validation fails" do
      compensation.errors.add(:annual_ctc, "must be greater than 0")
      allow(Compensations::Update).to receive(:call).and_raise(ActiveRecord::RecordInvalid.new(compensation))

      patch :update, params: { id: compensation.id, compensation: { annual_ctc: "0" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Validation failed", "details" => { "annual_ctc" => [ "must be greater than 0" ] })
    end
  end

  describe "DELETE #destroy" do
    it "destroys through the service and returns 204" do
      allow(Compensations::Destroy).to receive(:call)

      delete :destroy, params: { id: compensation.id }

      expect(response).to have_http_status(:no_content)
      expect(Compensations::Destroy).to have_received(:call).with(actor: user, compensation:)
    end
  end

  describe "POST #approve" do
    it "approves through the service and renders the compensation" do
      allow(Compensations::Approve).to receive(:call)

      post :approve, params: { id: compensation.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => compensation.id)
      expect(Compensations::Approve).to have_received(:call).with(actor: user, compensation:)
    end
  end

  describe "GET #breakdown" do
    let(:statement) { instance_double(Payroll::AnnualStatement) }

    before do
      allow(Breakdowns::Statement).to receive(:for_compensation).with(compensation).and_return(statement)
      allow(AuditLogger).to receive(:log)
    end

    it "renders the statement and compensation as JSON by default" do
      stub_serializer(StatementSerializer, statement, { "annual_ctc" => "1200000.0" })

      get :breakdown, params: { id: compensation.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("annual_ctc" => "1200000.0", "compensation" => { "id" => compensation.id })
      expect(controller).to have_received(:authorize).with(compensation, :breakdown?)
    end

    it "sends an audited .xlsx download" do
      allow(Exports::BreakdownWorkbook).to receive(:xlsx)
        .with(employee:, compensation:, statement:).and_return("XLSX")

      get :breakdown, params: { id: compensation.id, format: "xlsx" }

      expect(response.body).to eq("XLSX")
      expect(response.media_type).to eq(FileDownloads::XLSX)
      expect(response.headers["Content-Disposition"]).to include('attachment; filename="E-001-salary-breakdown.xlsx"')
      expect(AuditLogger).to have_received(:log).with(hash_including(action: "breakdown.download", resource: employee))
    end

    it "sends a .pdf download" do
      allow(Exports::BreakdownPdf).to receive(:render).with(employee:, compensation:, statement:).and_return("%PDF")

      get :breakdown, params: { id: compensation.id, format: "pdf" }

      expect(response.body).to eq("%PDF")
      expect(response.media_type).to eq("application/pdf")
    end
  end
end
