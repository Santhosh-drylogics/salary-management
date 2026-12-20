require "rails_helper"

RSpec.describe Api::V1::EmployeesController, type: :controller do
  let(:permissions) { [] }
  let!(:user) { sign_in(permissions:) }
  let(:employee) { build_stubbed(:employee, employee_code: "E00001", first_name: "Asha", last_name: "Rao") }
  let(:employees) { fake_relation([ employee ], name: "employees", count: 42, found: employee) }

  before do
    permit_all!
    scope_returns(Employee, employees)
  end

  describe "GET #index" do
    before { stub_serializer(EmployeeSerializer, employee, { "id" => employee.id }, viewer: user) }

    it "renders the first page sorted by name with the total" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ { "id" => employee.id } ], "meta" => { "page" => 1, "per_page" => 25, "total" => 42 })
      expect(employees).to have_received(:search).with(nil)
      expect(employees).to have_received(:order).with(last_name: :asc, first_name: :asc)
      expect(employees).to have_received(:order).with(:id)
      expect(employees).to have_received(:offset).with(0)
      expect(employees).to have_received(:limit).with(25)
      expect(employees).not_to have_received(:where)
      expect(controller).to have_received(:authorize).with(Employee)
    end

    it "applies the search, filters, sort column and direction" do
      get :index, params: { q: "asha", department_id: "4", country_code: "in", designation_id: "7", active: "false",
                            sort: "email", direction: "desc" }

      expect(employees).to have_received(:search).with("asha")
      expect(employees).to have_received(:where).with(department_id: "4")
      expect(employees).to have_received(:where).with(country_code: "IN")
      expect(employees).to have_received(:where).with(designation_id: "7")
      expect(employees).to have_received(:where).with(active: false)
      expect(employees).to have_received(:order).with(email: :desc)
    end

    it "falls back to the name sort for an unknown column" do
      get :index, params: { sort: "salary; DROP TABLE", direction: "sideways" }

      expect(employees).to have_received(:order).with(last_name: :asc, first_name: :asc)
    end

    it "clamps page and per_page" do
      get :index, params: { page: "3", per_page: "1000" }

      expect(json["meta"]).to include("page" => 3, "per_page" => 100)
      expect(employees).to have_received(:offset).with(200)
      expect(employees).to have_received(:limit).with(100)
    end

    it "treats page 0 as page 1 and per_page 0 as 1" do
      get :index, params: { page: "0", per_page: "0" }

      expect(json["meta"]).to include("page" => 1, "per_page" => 1)
    end
  end

  describe "GET #export" do
    let(:other) do
      build_stubbed(:employee, employee_code: "E00002", first_name: "=HYPERLINK(1)", last_name: "-Neg", email: "@x.com")
    end
    let(:employees) { fake_relation([ employee, other ], name: "employees") }
    let(:compensation) do
      build_stubbed(:compensation, employee:, salary_structure: nil, created_by: user, annual_ctc: 1_200_000, currency: "INR")
    end

    before do
      allow(AuditLogger).to receive(:log)
      allow(employee).to receive(:current_compensation).and_return(compensation)
      allow(other).to receive(:current_compensation).and_return(nil)
    end

    def csv = CSV.parse(response.body)

    it "sends a CSV without salaries and neutralises formula cells" do
      travel_to(Time.zone.local(2027, 1, 10, 12)) { get :export, params: { country_code: "in" } }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("employees-2027-01-10.csv")
      expect(csv.first).to eq(%w[employee_code first_name last_name email department designation country_code active])
      expect(csv[1]).to eq([ "E00001", "Asha", "Rao", employee.email, employee.department.name, employee.designation.name,
                             "IN", "true" ])
      expect(csv[2][1..3]).to eq([ "'=HYPERLINK(1)", "'-Neg", "'@x.com" ])
      expect(employees).to have_received(:where).with(country_code: "IN")
      expect(employees).to have_received(:order).with(:employee_code)
      expect(controller).to have_received(:authorize).with(Employee, :export?)
      expect(AuditLogger).to have_received(:log).with(
        action: "employees.export", actor: user,
        metadata: { count: 2, include_salary: false, filters: { "country_code" => "in" } }
      )
    end

    context "when the viewer may read salaries" do
      let(:permissions) { [ "salaries.read" ] }

      it "adds the current compensation columns (blank when there is none)" do
        get :export

        expect(csv.first.last(3)).to eq(%w[annual_ctc currency effective_from])
        expect(csv[1].last(3)).to eq([ "1200000.0", "INR", "2026-04-01" ])
        expect(csv[2].last(3)).to eq([ "", "", "" ])
        expect(AuditLogger).to have_received(:log).with(hash_including(metadata: hash_including(include_salary: true)))
      end
    end
  end

  describe "GET #show" do
    it "renders the employee in detail" do
      stub_serializer(EmployeeSerializer, employee, { "id" => employee.id }, viewer: user, detail: true)

      get :show, params: { id: employee.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => employee.id)
      expect(employees).to have_received(:find).with(employee.id.to_s)
      expect(controller).to have_received(:authorize).with(employee)
    end

    it "is a 404 for an out-of-scope id" do
      allow(employees).to receive(:find) { not_found! }

      get :show, params: { id: 1 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST #create" do
    before { stub_serializer(EmployeeSerializer, employee, { "id" => employee.id }, viewer: user, detail: true) }

    it "creates through the service with the policy's permitted attributes" do
      allow(Employees::Create).to receive(:call).and_return(employee)

      post :create, params: { employee: { first_name: "Asha", pan: "ABCDE1234F", id: "1", role: "admin" } }

      expect(response).to have_http_status(:created)
      expect(json).to eq("id" => employee.id)
      expect(controller).to have_received(:authorize).with(Employee, :new?)
      expect(Employees::Create).to have_received(:call) do |actor:, attributes:|
        expect(actor).to eq(user)
        expect(attributes.to_h).to eq("first_name" => "Asha", "pan" => "ABCDE1234F")
      end
    end

    it "is a 400 without an employee payload" do
      post :create, params: {}

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PATCH #update" do
    it "updates through the service and renders the employee" do
      stub_serializer(EmployeeSerializer, employee, { "id" => employee.id }, viewer: user, detail: true)
      allow(Employees::Update).to receive(:call)

      patch :update, params: { id: employee.id, employee: { last_name: "Iyer" } }

      expect(response).to have_http_status(:ok)
      expect(Employees::Update).to have_received(:call) do |actor:, employee:, attributes:|
        expect([ actor, employee ]).to eq([ user, self.employee ])
        expect(attributes.to_h).to eq("last_name" => "Iyer")
      end
    end
  end

  describe "DELETE #destroy" do
    before { allow(AuditLogger).to receive(:log) }

    it "destroys the employee, audits it and returns 204" do
      allow(employee).to receive(:destroy).and_return(true)

      delete :destroy, params: { id: employee.id }

      expect(response).to have_http_status(:no_content)
      expect(AuditLogger).to have_received(:log).with(action: "employee.destroy", actor: user, resource: employee,
                                                      metadata: { employee_code: "E00001" })
    end

    it "is a 422 with the reasons when the employee cannot be deleted" do
      allow(employee).to receive(:destroy) { employee.errors.add(:base, "has payroll entries") && false }

      delete :destroy, params: { id: employee.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Cannot delete", "details" => { "base" => [ "has payroll entries" ] })
      expect(AuditLogger).not_to have_received(:log)
    end
  end

  describe "GET #breakdown" do
    let(:compensation) { build_stubbed(:compensation, employee:, salary_structure: nil, created_by: user) }
    let(:statement) { instance_double(Payroll::AnnualStatement) }

    it "renders the current compensation's breakdown" do
      allow(employee).to receive(:current_compensation).and_return(compensation)
      allow(Breakdowns::Statement).to receive(:for_compensation).with(compensation).and_return(statement)
      stub_serializer(StatementSerializer, statement, { "rows" => [] })
      stub_serializer(CompensationSerializer, compensation, { "id" => compensation.id })

      get :breakdown, params: { id: employee.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("rows" => [], "compensation" => { "id" => compensation.id })
      expect(controller).to have_received(:authorize).with(compensation, :breakdown?)
    end

    it "is a 404 when the employee has no current compensation" do
      allow(employee).to receive(:current_compensation).and_return(nil)

      get :breakdown, params: { id: employee.id }

      expect(response).to have_http_status(:not_found)
      expect(controller).not_to have_received(:authorize)
    end
  end

  describe "GET #breakdown_preview" do
    let(:structure) { instance_double(SalaryStructure) }
    let(:structures) { fake_relation([ structure ], name: "structures", found: structure) }
    let(:statement) { instance_double(Payroll::AnnualStatement) }

    before do
      scope_returns(SalaryStructure, structures)
      allow(Breakdowns::Statement).to receive(:call).and_return(statement)
      stub_serializer(StatementSerializer, statement, { "annual_ctc" => "900000.0" })
    end

    it "computes a statement for the unsaved CTC and structure as of today" do
      travel_to(Time.zone.local(2027, 1, 10, 12)) do
        get :breakdown_preview, params: { id: employee.id, salary_structure_id: "5", annual_ctc: "900000" }
      end

      expect(response).to have_http_status(:ok)
      expect(json).to eq("annual_ctc" => "900000.0")
      expect(controller).to have_received(:authorize).with(employee, :preview_breakdown?)
      expect(structures).to have_received(:find).with("5")
      expect(Breakdowns::Statement).to have_received(:call)
        .with(employee:, annual_ctc: BigDecimal("900000"), structure:, date: Date.new(2027, 1, 10))
    end

    it "uses the given effective date" do
      get :breakdown_preview, params: { id: employee.id, salary_structure_id: "5", annual_ctc: "1", effective_from: "2027-01-15" }

      expect(Breakdowns::Statement).to have_received(:call).with(hash_including(date: Date.new(2027, 1, 15)))
    end

    it "is a 400 when annual_ctc is not a number" do
      get :breakdown_preview, params: { id: employee.id, salary_structure_id: "5", annual_ctc: "lots" }

      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "annual_ctc must be a number and effective_from a date")
    end

    it "is a 400 when effective_from is not a date" do
      get :breakdown_preview, params: { id: employee.id, salary_structure_id: "5", annual_ctc: "1", effective_from: "2027-13-45" }

      expect(response).to have_http_status(:bad_request)
    end

    it "is a 400 without a structure" do
      get :breakdown_preview, params: { id: employee.id, annual_ctc: "1" }

      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to include("salary_structure_id")
    end
  end
end
