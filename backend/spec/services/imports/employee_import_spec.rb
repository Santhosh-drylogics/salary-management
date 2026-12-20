require "rails_helper"

RSpec.describe Imports::EmployeeImport do
  include_context "payroll setup"

  let!(:eng) { create(:department, name: "Engineering", code: "ENG") }
  let!(:engineer) { create(:designation, department: eng, name: "Software Engineer") }
  let(:actor) { create(:user, :hr_admin) }
  let(:good) do
    { "employee_code" => "NEW001", "first_name" => "Nina", "last_name" => "Rao", "email" => "nina@example.com",
      "department_code" => "eng", "designation" => "SOFTWARE ENGINEER", "country_code" => "IN", "date_of_joining" => "2026-04-01",
      "work_state" => "KA", "pan" => "ABCDE1234F", "tax_regime" => "OLD", "annual_ctc" => "9,00,000" }
  end

  around { |example| Dir.mktmpdir("employee-import") { |dir| @dir = dir; example.run } }

  before { allow(AuditLogger).to receive(:log) }

  # Writes an .xlsx with the given header and rows (cells keep their Ruby type, so dates and numbers stay typed).
  def workbook(rows, headers: described_class::HEADERS)
    path = File.join(@dir, "import-#{SecureRandom.hex(4)}.xlsx")
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Employees") do |ws|
      ws.add_row headers
      rows.each { |r| ws.add_row(headers.map { r[it] }) }
    end
    package.serialize(path)
    path
  end

  def import(rows, commit: false, **opts) = described_class.call(actor:, file_path: workbook(rows, **opts), commit:)
  def errors(result) = result.errors.map { [ it.row, it.field ] }

  describe ".template" do
    it "is a workbook with the import headers and an instructions sheet" do
      path = File.join(@dir, "template.xlsx")
      File.binwrite(path, described_class.template)
      book = Roo::Spreadsheet.open(path, extension: :xlsx)

      expect(book.sheets).to eq(%w[Employees Instructions])
      expect(book.sheet("Employees").row(1)).to eq(described_class::HEADERS)
      instructions = book.sheet("Instructions")
      expect(instructions.row(1)).to eq([ "Column", "Required", "Format / notes" ])
      expect(instructions.row(2)).to eq([ "employee_code", "yes", "Unique code, e.g. EMP-0101" ])
      expect(instructions.row(9)).to eq([ "date_of_joining", nil, "YYYY-MM-DD" ])
      expect(instructions.row(instructions.last_row).first).to start_with("Fill one row per employee")
    end
  end

  describe "authorization" do
    it "denies an actor without organization-wide create permissions, before reading the file" do
      allow(AuditLogger).to receive(:denied)
      scoped = create(:user, :hr_manager, countries: [ "IN" ])
      expect { described_class.call(actor: scoped, file_path: "/nonexistent.xlsx") }
        .to raise_error(ApplicationService::AuditedNotAuthorizedError)
      expect(AuditLogger).to have_received(:denied).with(hash_including(action: "import.employees", resource: nil))
    end
  end

  describe "reading the sheet" do
    it "refuses a sheet without the required columns" do
      expect { import([ good ], headers: %w[employee_code first_name email]) }
        .to raise_error(ApplicationService::Invalid, "Missing required columns: last_name, department_code, designation, " \
                                                     "country_code (download the template)")
    end

    it "accepts headers in any case and order, ignores unknown columns and skips blank rows" do
      headers = [ "  Email ", "EMPLOYEE_CODE", "first_name", "last_name", "department_code", "designation", "country_code", "notes" ]
      rows = [ { "  Email " => "a@example.com", "EMPLOYEE_CODE" => " A1 ", "first_name" => "A", "last_name" => "B", "department_code" => "ENG",
                 "designation" => "Software Engineer", "country_code" => "US", "notes" => "x" }, { "first_name" => "  " } ]
      result = described_class.call(actor:, file_path: workbook(rows, headers:), commit: true)
      expect(result).to have_attributes(rows: 1, created: 1, errors: [], committed: true)
      expect(Employee.find_by!(employee_code: "A1")).to have_attributes(email: "a@example.com", country_code: "US")
    end
  end

  describe "dry run" do
    it "validates every row without saving anything and logs a dry run" do
      result = nil
      expect { result = import([ good ]) }.to not_change(Employee, :count).and not_change(Compensation, :count)
      expect(result).to have_attributes(rows: 1, created: 0, errors: [], committed: false)
      expect(AuditLogger).to have_received(:log).once
      expect(AuditLogger).to have_received(:log).with(action: "import.employees.dry_run", actor:, metadata: { rows: 1, created: 0, errors: 0 })
    end

    it "reports each bad row with its field" do
      rows = [
        good,
        good.merge("employee_code" => "N2", "email" => "n2@example.com", "pan" => "BAD"),
        good.merge("employee_code" => "N3", "email" => "n3@example.com", "pan" => nil, "department_code" => "NOPE"),
        good.merge("employee_code" => "N4", "email" => "n4@example.com", "pan" => nil, "designation" => "Chef"),
        good.merge("employee_code" => "N5", "email" => "n5@example.com", "pan" => nil, "salary_structure" => "Missing")
      ]
      result = import(rows)
      expect(errors(result)).to eq([ [ 3, "pan" ], [ 4, "department_code" ], [ 5, "designation" ], [ 6, "salary_structure" ] ])
      expect(result.errors.map(&:message)).to eq([ "Pan must look like ABCDE1234F", "unknown department NOPE",
                                                   "no designation Chef in ENG", "no active structure Missing for IN" ])
      expect(AuditLogger).to have_received(:log).with(hash_including(action: "import.employees.dry_run", metadata: { rows: 5, created: 0, errors: 4 }))
    end
  end

  describe "commit" do
    it "creates employees with approved compensations and audits each row" do
      result = import([ good ], commit: true)

      expect(result).to have_attributes(rows: 1, created: 1, errors: [], committed: true)
      employee = Employee.find_by!(employee_code: "NEW001")
      expect(employee).to have_attributes(department: eng, designation: engineer, tax_regime: "old", work_state: "KA",
                                          pan: "ABCDE1234F", pf_opted_out: false, date_of_joining: Date.new(2026, 4, 1))
      compensation = employee.compensations.sole
      expect(compensation).to have_attributes(annual_ctc: 900_000, currency: "INR", status: "approved", salary_structure: structure,
                                              effective_from: Date.new(2026, 4, 1), created_by: actor, approved_by: actor)
      expect(AuditLogger).to have_received(:log).with(action: "import.employee", actor:, resource: employee,
                                                      metadata: { row: 2, compensation_id: compensation.id })
      expect(AuditLogger).to have_received(:log).with(action: "import.employees.commit", actor:, metadata: { rows: 1, created: 1, errors: 0 })
    end

    it "saves all rows or none" do
      rows = [ good, good.merge("employee_code" => "N2", "email" => "n2@example.com", "pan" => nil, "department_code" => "NOPE") ]
      result = nil
      expect { result = import(rows, commit: true) }.to not_change(Employee, :count).and not_change(Compensation, :count)
      expect(result).to have_attributes(created: 0, committed: false)
      expect(result.as_json).to eq(rows: 2, created: 0, committed: false,
                                   errors: [ { row: 3, field: "department_code", message: "unknown department NOPE" } ])
      expect(AuditLogger).to have_received(:log).with(hash_including(action: "import.employees.dry_run"))
    end
  end

  describe "cell values" do
    it "reads typed cells: whole-number floats as text, dates as dates, yes as PF opt-out, blank regime as new" do
      row = good.merge("uan" => 123_456_789_012.0, "bank_account_number" => 12_345_678.0, "date_of_joining" => Date.new(2026, 5, 4),
                       "ifsc" => "hdfc0001234", "esi_number" => "1234567890", "pf_opted_out" => "Yes", "tax_regime" => nil,
                       "annual_ctc" => 1_200_000, "ctc_effective_from" => "2026-06-01", "salary_structure" => "standard india")
      import([ row ], commit: true)
      employee = Employee.find_by!(employee_code: "NEW001")
      expect(employee).to have_attributes(uan: "123456789012", bank_account_number: "12345678", date_of_joining: Date.new(2026, 5, 4),
                                          ifsc: "HDFC0001234", esi_number: "1234567890", pf_opted_out: true, tax_regime: "new")
      expect(employee.compensations.sole).to have_attributes(annual_ctc: 1_200_000, effective_from: Date.new(2026, 6, 1))
    end

    it "treats an unreadable date as missing and defaults the CTC date to today" do
      travel_to(Date.new(2026, 7, 9)) do
        import([ good.merge("date_of_joining" => "01/04/2026", "ctc_effective_from" => "soon") ], commit: true)
      end
      employee = Employee.find_by!(employee_code: "NEW001")
      expect(employee.date_of_joining).to be_nil
      expect(employee.compensations.sole.effective_from).to eq(Date.new(2026, 7, 9))
    end

    it "creates no compensation when the CTC is empty" do
      import([ good.merge("annual_ctc" => nil) ], commit: true)
      expect(Employee.find_by!(employee_code: "NEW001").compensations).to be_empty
      expect(AuditLogger).to have_received(:log).with(hash_including(action: "import.employee", metadata: hash_including(compensation_id: nil)))
    end
  end

  describe "compensation" do
    it "creates a USD compensation without a structure outside India" do
      import([ good.merge("country_code" => "US", "pan" => nil, "work_state" => nil, "annual_ctc" => "150000") ], commit: true)
      expect(Employee.find_by!(employee_code: "NEW001").compensations.sole)
        .to have_attributes(currency: "USD", salary_structure: nil, annual_ctc: 150_000)
    end

    it "needs a structure name when the country has several active structures" do
      PayrollFixtures.standard_structure!(name: "Second")
      result = import([ good ])
      expect(result.errors.map(&:message)).to eq([ "name one of the active structures for IN" ])
    end

    it "reports a CTC the structure can't produce" do
      result = import([ good.merge("annual_ctc" => "10000") ])
      expect(errors(result)).to eq([ [ 2, "annual_ctc" ] ])
      expect(result.errors.first.message).to match(/exceed/)
    end

    it "reports compensation validation errors" do
      result = import([ good.merge("annual_ctc" => "-5") ])
      expect(errors(result)).to eq([ [ 2, "annual_ctc" ] ])
      expect(result.errors.first.message).to eq("Annual ctc must be greater than 0")
    end
  end
end
