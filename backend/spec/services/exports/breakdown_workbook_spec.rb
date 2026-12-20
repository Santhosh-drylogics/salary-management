require "rails_helper"

RSpec.describe Exports::BreakdownWorkbook do
  include_context "payroll setup"

  let(:department) { create(:department, name: "Engineering") }
  let(:employee) do
    create(:employee, department:, designation: create(:designation, department:, name: "Engineer"), first_name: "Asha",
                      last_name: "Rao", employee_code: "E00042", work_state: "KA")
  end

  around { |example| travel_to(Time.zone.local(2026, 6, 15, 10, 30)) { example.run } }

  def row_of(rows, label) = rows.index { |r| r[0] == label } + 1

  describe ".xlsx" do
    let(:compensation) { create(:compensation, :approved, employee:, annual_ctc: 1_200_000) }
    let(:statement) { Breakdowns::Statement.for_compensation(compensation) }
    let(:data) { described_class.xlsx(employee:, compensation:, statement:) }
    let(:book) { xlsx_book(data) }
    let(:rows) { sheet_rows(book.sheet(0)) }

    it "has a breakdown sheet and a tax sheet" do
      expect(book.sheets).to eq([ "Salary breakdown", "Salary breakdown tax" ])
    end

    it "writes the header facts, with the CTC as a number" do
      expect(rows[0][0]).to eq("Salary breakdown")
      expect(rows[1][0]).to eq("Statutory values not yet verified by Finance – for review only")
      facts = rows[2..8].to_h { |r| r.first(2) }
      expect(facts).to eq(
        "Employee" => "Asha Rao (E00042)", "Department" => "Engineering · Engineer", "Annual CTC" => 1_200_000,
        "Effective from" => "2026-04-01", "Structure" => "Standard India v1", "Tax regime" => "New",
        "Generated" => "15 Jun 2026 10:30 by Salary Assessment"
      )
    end

    it "lists each section's components as numbers with SUM totals, then CTC and net formulas" do
      expect(rows).to include([ "Component", "Code", "Monthly", "Annual" ], [ "Basic", "BASIC", 40_000, 480_000 ])
      expect(rows.map(&:first)).to include("Earnings", "Employer contributions", "Deductions")
      xml = sheet_xml(data)
      earn = row_of(rows, "Earnings")
      gross = row_of(rows, "Gross salary")
      er = row_of(rows, "Total employer contributions")
      ded = row_of(rows, "Total deductions (estimated)")
      expect(xml).to match(%r{<c r="C#{gross}"[^>]*><f>SUM\(C#{earn + 1}:C#{gross - 1}\)</f>})
      expect(xml).to match(%r{<c r="D#{er}"[^>]*><f>SUM\(D#{gross + 2}:D#{er - 1}\)</f>})
      expect(xml).to match(%r{<c r="C#{row_of(rows, 'Cost to company (CTC)')}"[^>]*><f>C#{gross}\+C#{er}</f>})
      expect(xml).to match(%r{<c r="D#{row_of(rows, 'Net take-home (estimated)')}"[^>]*><f>D#{gross}-D#{ded}</f>})
      expect(rows.last.first).to start_with("Deductions are estimates")
    end

    it "writes the tax working sheet" do
      tax = sheet_rows(book.sheet(1))
      expect(tax.first).to eq([ "Income tax working (new regime, estimated)", nil ])
      expect(tax.map(&:first)).to include("Projected taxable salary", "Taxable income", "Annual tax incl. cess")
      expect(tax.find { |r| r[0] == "Projected taxable salary" }[1]).to eq(statement.tax[:projected][:taxable].to_f)
      expect(tax.select { |r| r[0].start_with?("less ") }.map(&:last)).to all(be_negative)
    end
  end

  describe "#add" do
    let(:statement) do
      Payroll::AnnualStatement::Result.new(
        annual_ctc: BigDecimal("120000"), trace: [], unverified: false,
        rows: [ Payroll::AnnualStatement::Row.new(code: "BASIC", name: "Basic", kind: "earning", monthly: BigDecimal("10000"),
                                                  annual: BigDecimal("120000")) ],
        totals: {}, tax: { regime: "new" }
      )
    end

    it "adds a preview sheet without employer contributions, deductions, warning or tax sheet" do
      package = Axlsx::Package.new
      book = described_class.new(package.workbook)
      expect(book.add(employee:, compensation: nil, statement:, sheet: "E:1/2")).to equal(book)
      data = package.to_stream.read

      workbook = xlsx_book(data)
      expect(workbook.sheets).to eq([ "E-1-2" ])
      rows = sheet_rows(workbook.sheet(0))
      expect(rows[1][0]).to eq("Employee")
      facts = rows[1..7].to_h { |r| r.first(2) }
      expect(facts).to include("Effective from" => "preview", "Structure" => nil)
      expect(rows.map(&:first)).not_to include("Employer contributions", "Deductions")
      gross = row_of(rows, "Gross salary")
      xml = sheet_xml(data)
      expect(xml).to match(%r{<c r="C#{row_of(rows, 'Cost to company (CTC)')}"[^>]*><f>C#{gross}</f>})
      expect(xml).to match(%r{<c r="D#{row_of(rows, 'Net take-home (estimated)')}"[^>]*><f>D#{gross}</f>})
    end
  end
end
