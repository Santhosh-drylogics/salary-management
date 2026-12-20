require "rails_helper"

RSpec.describe "Employee import (one-time migration)" do
  include_context "payroll setup"

  let!(:eng) { create(:department, name: "Engineering", code: "ENG") }
  let!(:designation) { create(:designation, department: eng, name: "Software Engineer") }
  let(:hr_admin) { create(:user, :hr_admin) }

  def workbook(rows)
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Employees") do |ws|
      ws.add_row Imports::EmployeeImport::HEADERS
      rows.each { |r| ws.add_row Imports::EmployeeImport::HEADERS.map { r[_1] }, types: Array.new(Imports::EmployeeImport::HEADERS.size, :string) }
    end
    file = Tempfile.new([ "import", ".xlsx" ])
    package.serialize(file.path)
    Rack::Test::UploadedFile.new(file.path, FileDownloads::XLSX)
  end

  let(:good) do
    { "employee_code" => "NEW001", "first_name" => "Nina", "last_name" => "Rao", "email" => "nina@example.com",
      "department_code" => "ENG", "designation" => "software engineer", "country_code" => "IN", "date_of_joining" => "2026-04-01",
      "work_state" => "KA", "pan" => "ABCDE1234F", "tax_regime" => "old", "annual_ctc" => "900000" }
  end

  it "serves the template" do
    get "/api/v1/imports/template", headers: auth_headers(hr_admin)
    expect(response.media_type).to eq(FileDownloads::XLSX)
  end

  it "dry-runs without saving, reporting every bad row" do
    file = workbook([ good, good.merge("employee_code" => "NEW002", "email" => "x@example.com", "pan" => "BAD", "department_code" => "ENG") ])
    expect { post "/api/v1/imports", params: { file: }, headers: auth_headers(hr_admin) }.not_to change(Employee, :count)
    expect(json).to include("rows" => 2, "committed" => false)
    expect(json["errors"].map { [ _1["row"], _1["field"] ] }).to include([ 3, "pan" ])
  end

  it "commits all rows or none" do
    bad = workbook([ good, good.merge("employee_code" => "NEW002", "email" => "y@example.com", "department_code" => "NOPE") ])
    expect { post "/api/v1/imports", params: { file: bad, commit: true }, headers: auth_headers(hr_admin) }.not_to change(Employee, :count)
    expect(json["committed"]).to be false

    post "/api/v1/imports", params: { file: workbook([ good ]), commit: true }, headers: auth_headers(hr_admin)
    expect(response).to have_http_status(:created)
    employee = Employee.find_by!(employee_code: "NEW001")
    expect(employee.current_compensation).to have_attributes(annual_ctc: 900_000, status: "approved", salary_structure: structure)
    expect(AuditLog.where(action: "import.employee", resource_id: employee.id)).to exist
  end

  it "needs organization-wide create permissions" do
    post "/api/v1/imports", params: { file: workbook([ good ]) }, headers: auth_headers(create(:user, :hr_manager, countries: [ "IN" ]))
    expect(response).to have_http_status(:forbidden)
  end
end
