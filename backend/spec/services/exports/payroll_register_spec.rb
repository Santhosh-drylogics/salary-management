require "rails_helper"

RSpec.describe Exports::PayrollRegister do
  include_context "payroll setup"

  let(:eng) { create(:department, name: "Engineering") }
  let(:fin) { create(:department, name: "Finance") }

  def person(code, department, state)
    designation = Designation.find_or_create_by!(department:, name: "#{department.name} staff") { |d| d.level = 2 }
    create(:employee, employee_code: code, department:, work_state: state, first_name: code, last_name: "K", designation:)
  end

  let(:run) { payroll_run!(period: Date.new(2026, 5, 1), status: "computed") }
  let(:pf_snapshot) { { "pf" => { "wage" => "15000", "eps" => "1250" } } }
  let(:pf_lines) { [ line_item("PF_EE", "PF employee", "deduction", 1_800, 500), line_item("PF_ER", "PF employer", "employer_contribution", 1_800, 600) ] }
  let(:pt) { line_item("PT", "Professional Tax", "deduction", 200, 520) }

  let!(:e002) do
    payroll_entry!(run, person("E002", eng, "KA"), gross: 30_000, deductions: 2_000, net: 28_000, employer_cost: 31_800,
                                                   paid_days: 29, lop_days: 1, snapshot: pf_snapshot,
                                                   lines: [ line_item("BASIC", "Basic", "earning", 30_000, 10), pt, *pf_lines ])
  end
  let!(:e001) do
    payroll_entry!(run, person("E001", eng, "KA"), gross: 60_000, deductions: 5_000, net: 55_000, employer_cost: 61_800,
                                                   snapshot: pf_snapshot,
                                                   lines: [ line_item("TDS", "Income Tax", "deduction", 3_000, 530), pt, *pf_lines,
                                                            line_item("HRA", "HRA", "earning", 20_000, 20),
                                                            line_item("BASIC", "Basic", "earning", 40_000, 10) ])
  end
  let!(:f001) do
    payroll_entry!(run, person("F001", fin, "MH"), gross: 20_000, deductions: 2_000, net: 18_000, employer_cost: 21_800,
                                                   snapshot: pf_snapshot,
                                                   lines: [ line_item("BASIC", "Basic", "earning", 20_000, 10), pt, *pf_lines ])
  end
  let!(:f002) do
    payroll_entry!(run, person("F002", fin, nil), gross: 15_000, deductions: 113, net: 14_887, employer_cost: 15_488,
                                                  lines: [ line_item("BASIC", "Basic", "earning", 15_000, 10),
                                                           line_item("ESI_EE", "ESI employee", "deduction", 113, 510),
                                                           line_item("ESI_ER", "ESI employer", "employer_contribution", 488, 610) ])
  end

  before { payroll_entry!(run, person("F003", fin, "MH"), status: "error") }

  around { |example| travel_to(Time.zone.local(2026, 6, 2, 9, 5)) { example.run } }

  let(:data) { described_class.xlsx(run:, entries: run.payroll_entries) }
  let(:book) { xlsx_book(data) }

  it "has register, summary and statutory sheets" do
    expect(book.sheets).to eq(%w[Register Summary Statutory])
  end

  describe "Register sheet" do
    let(:rows) { sheet_rows(book.sheet("Register")) }

    it "titles a draft run and counts the ok entries" do
      expect(rows[0][0]).to eq("Payroll register – May 2026 (DRAFT)")
      expect(rows[1][0]).to eq("4 employees · generated 02 Jun 2026 09:05")
    end

    it "orders component columns earnings, deductions, then employer contributions, by display order" do
      expect(rows[2]).to eq([ "Employee code", "Name", "Department", "Designation", "State", "Paid days", "LOP days",
                              "Basic", "HRA", "Gross", "PF employee", "ESI employee", "Professional Tax", "Income Tax",
                              "Total deductions", "Net pay", "PF employer", "ESI employer", "Employer cost" ])
    end

    it "writes one row per ok entry grouped by department, with 0 for missing components" do
      expect(rows[3]).to eq([ "E001", "E001 K", "Engineering", "Engineering staff", "KA", 30, 0, 40_000, 20_000, 60_000,
                              1_800, 0, 200, 3_000, 5_000, 55_000, 1_800, 0, 61_800 ])
      expect(rows[4].first(10)).to eq([ "E002", "E002 K", "Engineering", "Engineering staff", "KA", 29, 1, 30_000, 0, 30_000 ])
      expect(rows[5][0]).to eq("Engineering subtotal")
      expect(rows[6..7].map(&:first)).to eq(%w[F001 F002])
      expect(rows[7][4]).to be_nil
      expect(rows[8][0]).to eq("Finance subtotal")
      expect(rows[9][0]).to eq("Grand total")
      expect(rows.map(&:first)).not_to include("F003")
    end

    it "uses SUBTOTAL formulas so the grand total doesn't double count" do
      xml = sheet_xml(data, 1)
      expect(xml).to include("<f>SUBTOTAL(9,F4:F5)</f>", "<f>SUBTOTAL(9,S4:S5)</f>", "<f>SUBTOTAL(9,F7:F8)</f>",
                             "<f>SUBTOTAL(9,F4:F9)</f>", "<f>SUBTOTAL(9,S4:S9)</f>")
      expect(xml).to include('<pane state="frozen" topLeftCell="C4" xSplit="2" ySplit="3" />') # names and headers frozen
    end

    it "drops the draft marker once approved" do
      approve_run!(run)
      expect(sheet_rows(xlsx_book(described_class.xlsx(run:, entries: run.payroll_entries)).sheet(0))[0][0])
        .to eq("Payroll register – May 2026")
    end
  end

  it "summarizes by department with SUM totals" do
    rows = sheet_rows(book.sheet("Summary"))
    expect(rows[0][0]).to eq("Summary by department – May 2026")
    expect(rows[1]).to eq([ "Department", "Employees", "Gross", "Deductions", "Net pay", "Employer cost" ])
    expect(rows[2]).to eq([ "Engineering", 2, 90_000, 7_000, 83_000, 93_600 ])
    expect(rows[3]).to eq([ "Finance", 2, 35_000, 2_113, 32_887, 37_288 ])
    expect(sheet_xml(data, 2)).to include("<f>SUM(B3:B4)</f>", "<f>SUM(F3:F4)</f>")
  end

  describe "Statutory sheet" do
    let(:expected) do
      [
        [ "PF wages", 3, 45_000 ], [ "PF employee", 3, 5_400 ], [ "PF employer", 3, 5_400 ],
        [ "of which EPS (pension)", 3, 3_750 ], [ "ESI employee", 1, 113 ], [ "ESI employer", 1, 488 ],
        [ "Income tax (TDS)", 1, 3_000 ]
      ]
    end

    def statutory_rows(workbook = book) = sheet_rows(workbook.sheet("Statutory"))

    it "totals PF, EPS, ESI and TDS, and professional tax by state" do
      rows = statutory_rows
      expect(rows[0][0]).to eq("Statutory totals – May 2026")
      expect(rows[2..8]).to eq(expected)
      expect(rows[10]).to eq([ "Professional tax by state", "Employees", "Amount" ])
      expect(rows[11..]).to eq([ [ "Karnataka", 2, 400 ], [ "Maharashtra", 1, 200 ], [ "—", 0, 0 ] ])
    end

    it "falls back to the default statutory component codes" do
      allow(PayrollSettings).to receive(:statutory_components).and_return({})
      expect(statutory_rows(xlsx_book(data))[2..8]).to eq(expected)
    end
  end

  it "only includes the entries it is given, and reports the row count" do
    register = described_class.new(run, run.payroll_entries.where(employee_id: e001.employee_id))
    rows = sheet_rows(xlsx_book(register.xlsx).sheet("Register"))
    expect(register.row_count).to eq(1)
    expect(rows[1][0]).to start_with("1 employees")
    expect(rows[2]).not_to include("ESI employee")
    expect(rows.map(&:first)).to eq([ rows[0][0], rows[1][0], "Employee code", "E001", "Engineering subtotal", "Grand total" ])
  end
end
