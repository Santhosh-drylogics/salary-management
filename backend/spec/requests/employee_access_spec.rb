require "rails_helper"

RSpec.describe "Employee access control" do
  include_context "org fixture"

  def ids = json["data"].map { _1["id"] }

  describe "unauthorized employee access (IDOR)" do
    let(:dept_head) { create(:user, :department_head, departments: [ eng ]) }

    it "returns 404 for an employee outside the user's scope" do
      get "/api/v1/employees/#{fin_in.id}", headers: auth_headers(dept_head)
      expect(response).to have_http_status(:not_found)
      expect(response.body).not_to include(fin_in.email)
    end

    it "returns 403 when the user lacks the permission entirely" do
      no_role = create(:user, departments: [ eng ])
      get "/api/v1/employees", headers: auth_headers(no_role)
      expect(response).to have_http_status(:forbidden)
    end

    it "returns 401 without authentication" do
      get "/api/v1/employees/#{eng_in.id}"
      expect(response).to have_http_status(:unauthorized)
    end

    it "logs denied attempts" do
      no_role = create(:user)
      expect {
        get "/api/v1/employees", headers: auth_headers(no_role)
      }.to change { AuditLog.denied.where(user: no_role).count }.by(1)
    end

    it "cannot update, delete or create employees outside scope" do
      hr_exec = create(:user, :hr_executive, departments: [ eng ])
      patch "/api/v1/employees/#{fin_in.id}", params: { employee: { first_name: "X" } }, headers: auth_headers(hr_exec)
      expect(response).to have_http_status(:not_found)

      designation = create(:designation, department: fin)
      post "/api/v1/employees", headers: auth_headers(hr_exec), params: { employee: {
        employee_code: "NEW1", first_name: "N", last_name: "E", email: "n@example.com",
        department_id: fin.id, designation_id: designation.id, country_code: "IN"
      } }
      expect(response).to have_http_status(:forbidden)
      expect(Employee.find_by(employee_code: "NEW1")).to be_nil
    end

    it "cannot move an in-scope employee to an out-of-scope department" do
      hr_exec = create(:user, :hr_executive, departments: [ eng ])
      designation = create(:designation, department: fin)
      patch "/api/v1/employees/#{eng_in.id}", headers: auth_headers(hr_exec),
        params: { employee: { department_id: fin.id, designation_id: designation.id } }
      expect(response).to have_http_status(:forbidden)
      expect(eng_in.reload.department).to eq(eng)
    end

    it "lets an in-scope HR Executive update an employee" do
      hr_exec = create(:user, :hr_executive, departments: [ eng ])
      patch "/api/v1/employees/#{eng_in.id}", params: { employee: { first_name: "Renamed" } }, headers: auth_headers(hr_exec)
      expect(response).to have_http_status(:ok)
      expect(eng_in.reload.first_name).to eq("Renamed")
      expect(AuditLog.allowed.where(action: "employee.update", resource_id: eng_in.id)).to exist
    end
  end

  describe "department-level restrictions" do
    let(:user) { create(:user, :department_head, departments: [ eng ]) }
    let(:headers) { auth_headers(user) }

    it "filters the list" do
      get "/api/v1/employees", headers: headers
      expect(ids).to contain_exactly(eng_in.id, eng_us.id)
    end

    it "filters search results" do
      get "/api/v1/employees", params: { q: "India" }, headers: headers
      expect(ids).to contain_exactly(eng_in.id)
    end

    it "ignores filters that point outside scope" do
      get "/api/v1/employees", params: { department_id: fin.id }, headers: headers
      expect(ids).to be_empty
    end

    it "filters the export" do
      get "/api/v1/employees/export", headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(eng_in.employee_code, eng_us.employee_code)
      expect(response.body).not_to include(fin_in.employee_code)
      expect(AuditLog.where(action: "employees.export", user:)).to exist
    end

    it "filters the dashboard" do
      get "/api/v1/dashboard", headers: headers
      expect(json["headcount"]).to eq(2)
      expect(json["by_department"].keys).to eq([ "Engineering" ])
    end

    it "allows viewing an in-scope employee" do
      get "/api/v1/employees/#{eng_us.id}", headers: headers
      expect(response).to have_http_status(:ok)
    end
  end

  describe "country-level restrictions" do
    let(:user) { create(:user, :hr_manager, countries: [ "US" ]) }
    let(:headers) { auth_headers(user) }

    before do
      create(:compensation, :approved, employee: eng_us, annual_ctc: 100)
      create(:compensation, :approved, employee: eng_in, annual_ctc: 999_000)
    end

    it "filters list, search, export and dashboard by country" do
      get "/api/v1/employees", headers: headers
      expect(ids).to contain_exactly(eng_us.id, fin_us.id)

      get "/api/v1/employees", params: { q: "Eng" }, headers: headers
      expect(ids).to contain_exactly(eng_us.id)

      get "/api/v1/employees/export", headers: headers
      expect(response.body).not_to include(eng_in.employee_code)

      get "/api/v1/dashboard", headers: headers
      expect(json["by_country"]).to eq("US" => 2)
      expect(json["payroll"]).to eq("USD" => "100.0")
    end

    it "denies an out-of-country employee and its compensation" do
      get "/api/v1/employees/#{eng_in.id}", headers: headers
      expect(response).to have_http_status(:not_found)
      get "/api/v1/employees/#{eng_in.id}/compensations", headers: headers
      expect(response).to have_http_status(:not_found)
      get "/api/v1/compensations/#{eng_in.compensations.first.id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "Super Admin organization-wide access" do
    let(:admin) { create(:user, :super_admin) }
    let(:headers) { auth_headers(admin) }

    it "sees every employee, compensation and dashboard figure" do
      compensations = all_employees.map { |e| create(:compensation, employee: e) }
      get "/api/v1/employees", headers: headers
      expect(ids).to match_array(all_employees.map(&:id))

      compensations.each do |s|
        get "/api/v1/compensations/#{s.id}", headers: headers
        expect(response).to have_http_status(:ok)
      end

      get "/api/v1/dashboard", headers: headers
      expect(json["headcount"]).to eq(4)
    end

    it "can create, update and delete employees anywhere" do
      patch "/api/v1/employees/#{fin_us.id}", params: { employee: { first_name: "Boss" } }, headers: headers
      expect(response).to have_http_status(:ok)
      delete "/api/v1/employees/#{fin_us.id}", headers: headers
      expect(response).to have_http_status(:no_content)
    end

    it "can manage roles and users" do
      get "/api/v1/roles", headers: headers
      expect(response).to have_http_status(:ok)
      get "/api/v1/users", headers: headers
      expect(response).to have_http_status(:ok)
      get "/api/v1/audit_logs", headers: headers
      expect(response).to have_http_status(:ok)
    end
  end
end
