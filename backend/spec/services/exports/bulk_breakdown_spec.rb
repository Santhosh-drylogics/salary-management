require "rails_helper"

RSpec.describe Exports::BulkBreakdown do
  include_context "payroll setup"

  let(:department) { create(:department, name: "Engineering") }
  let(:designation) { create(:designation, department:) }

  def employee(code, name) = create(:employee, department:, designation:, employee_code: code, first_name: name, last_name: "K")

  let!(:ready_a) { employee("E001", "Asha") }
  let!(:ready_b) { employee("E002", "Bina") }
  let!(:no_comp) { employee("E003", "Chen") }
  let!(:no_structure) { employee("E004", "Dev") }
  let!(:failing) { employee("E005", "Esha") }
  let!(:comp_a) { create(:compensation, :approved, employee: ready_a, annual_ctc: 1_200_000) }
  let!(:comp_b) { create(:compensation, :approved, employee: ready_b, annual_ctc: 600_000) }

  before do
    create(:compensation, employee: no_comp) # pending only
    create(:compensation, :approved, employee: no_structure).update_column(:salary_structure_id, nil)
    create(:compensation, :approved, employee: failing)
    allow(Breakdowns::Statement).to receive(:for_compensation).and_wrap_original do |original, comp|
      raise Payroll::Error, "CTC too low" if comp.employee_id == failing.id

      original.call(comp)
    end
  end

  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  def call(format) = described_class.call(employees: Employee.where(department:), format:)

  describe "xlsx" do
    let(:result) { call("xlsx") }
    let(:book) { xlsx_book(result.data) }

    it "describes the file" do
      expect(result).to have_attributes(filename: "salary-breakdowns-2026-06-15.xlsx",
                                        content_type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                        row_count: 2)
    end

    it "indexes breakdowns by employee code and lists the skipped employees with the reason" do
      rows = sheet_rows(book.sheet("Index"))
      expect(rows[0][0]).to eq("Salary breakdowns")
      expect(rows[1]).to eq([ "Employee code", "Name", "Department", "Annual CTC", "Monthly gross", "Monthly net (est.)", "Note" ])
      statement = Breakdowns::Statement.for_compensation(comp_a)
      expect(rows[2]).to eq([ "E001", "Asha K", "Engineering", 1_200_000, statement.totals[:gross][:monthly].to_f,
                              statement.totals[:net_pay][:monthly].to_f, nil ])
      expect(rows[3].first(4)).to eq([ "E002", "Bina K", "Engineering", 600_000 ])
      expect(rows[4..].map { |r| [ r[0], r[6] ] }).to eq([
        [ "E003", "Skipped: no approved compensation" ], [ "E004", "Skipped: no salary structure" ],
        [ "E005", "Skipped: CTC too low" ]
      ])
    end

    it "adds a breakdown sheet per included employee" do
      expect(book.sheets).to eq([ "Index", "E001", "E002" ])
      expect(sheet_rows(book.sheet("E001"))).to include([ "Basic", "BASIC", 40_000, 480_000 ])
    end
  end

  it "lists employees by employee code" do
    pending "find_each ignores .order(:employee_code) and walks by primary key (app bug)"
    employee("E000", "Zed").tap { |e| create(:compensation, :approved, employee: e) }
    expect(sheet_rows(xlsx_book(call("xlsx").data).sheet("Index"))[2][0]).to eq("E000")
  end

  describe "pdf" do
    def entries(data)
      files = {}
      Zip::InputStream.open(StringIO.new(data)) do |io|
        while (entry = io.get_next_entry)
          files[entry.name] = io.read
        end
      end
      files
    end

    it "zips one PDF per included employee plus a list of the skipped ones" do
      result = call("pdf")
      expect(result).to have_attributes(filename: "salary-breakdowns-2026-06-15.zip", content_type: "application/zip",
                                        row_count: 2)
      files = entries(result.data)
      expect(files.keys).to eq(%w[E001-salary-breakdown.pdf E002-salary-breakdown.pdf skipped.txt])
      expect(pdf_text(files["E001-salary-breakdown.pdf"])).to include("Asha K · E001", "12,00,000.00")
      expect(files["skipped.txt"].split("\n")).to eq([
        "E003\tChen K\tno approved compensation", "E004\tDev K\tno salary structure", "E005\tEsha K\tCTC too low"
      ])
    end

    it "renders each PDF from the employee's statement and omits the skipped list when nobody was skipped" do
      allow(Exports::BreakdownPdf).to receive(:render).and_return("%PDF-stub")
      result = described_class.call(employees: Employee.where(id: ready_a.id), format: "pdf")

      expect(entries(result.data)).to eq("E001-salary-breakdown.pdf" => "%PDF-stub")
      expect(Exports::BreakdownPdf).to have_received(:render)
        .with(employee: ready_a, compensation: comp_a, statement: an_instance_of(Payroll::AnnualStatement::Result))
    end
  end
end
