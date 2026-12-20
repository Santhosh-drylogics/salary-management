require "rails_helper"

RSpec.describe Exports::Reconciliation do
  let(:run) { payroll_run!(period: Date.new(2026, 5, 1), status: "computed") }
  let(:e001) { create(:employee, employee_code: "E001") }
  let(:e002) { create(:employee, employee_code: "E002") }
  let(:e003) { create(:employee, employee_code: "E003") }

  before do
    payroll_entry!(run, e001, gross: 60_000, deductions: 5_000, net: 55_000,
                              lines: [ line_item("BASIC", "Basic", "earning", 40_000), line_item("HRA", "HRA", "earning", 20_000) ])
    payroll_entry!(run, e002, gross: 30_000, deductions: 2_000, net: 28_000, lines: [ line_item("BASIC", "Basic", "earning", 30_000) ])
    payroll_entry!(run, e003, gross: 1, net: 1)
  end

  def upload(rows)
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "HR") { |ws| rows.each { |r| ws.add_row r } }
    file = Tempfile.new([ "hr", ".xlsx" ], binmode: true)
    file.write(package.to_stream.read)
    file.flush
    file.path
  end

  let(:input) do
    upload([
      [ " Employee_Code ", "basic", "GROSS", nil, "NET", "DEDUCTIONS" ],
      [ "E001", 40_000.5, 60_000, "ignored", 54_990, nil ],
      [ "", 1, 1, nil, 1, 1 ],
      [ "X999", 1, 1, nil, 1, 1 ],
      [ " E002 ", 30_000, 30_000, nil, 28_000, 2_000 ],
      [ "E003", 1, 1, nil, 1, 0 ]
    ])
  end
  let(:data) { described_class.xlsx(run:, entries: run.payroll_entries.where.not(employee: e003), file_path: input) }
  let(:book) { xlsx_book(data) }

  it "compares each employee's system figures with the spreadsheet, column by column" do
    rows = sheet_rows(book.sheet("Detail"))
    expect(rows[0][0]).to eq("Reconciliation – May 2026")
    expect(rows[1]).to eq([ "Employee code", "Column", "System", "Spreadsheet", "Difference" ])
    expect(rows[2..5]).to eq([
      [ "E001", "BASIC", 40_000, 40_000.5, -0.5 ], [ "E001", "GROSS", 60_000, 60_000, 0 ],
      [ "E001", "NET", 55_000, 54_990, 10 ], [ "E001", "DEDUCTIONS", 5_000, 0, 5_000 ]
    ])
    expect(rows[8..11]).to eq([
      [ "E002", "BASIC", 30_000, 30_000, 0 ], [ "E002", "GROSS", 30_000, 30_000, 0 ], [ "E002", "NET", 28_000, 28_000, 0 ],
      [ "E002", "DEDUCTIONS", 2_000, 2_000, 0 ]
    ])
  end

  it "flags codes that aren't in the run or the viewer's scope, and skips blank codes" do
    rows = sheet_rows(book.sheet("Detail"))
    expect(rows[6..7]).to eq([ [ "X999", "—", nil, nil, nil ], [ nil, "Not in this run (or outside your access scope)", nil, nil, nil ] ])
    expect(rows[12..13].map { |r| r.first(2) }).to eq([ [ "E003", "—" ], [ nil, "Not in this run (or outside your access scope)" ] ])
    expect(rows.size).to eq(14)
  end

  it "highlights differences above one rupee" do
    sheet = book.sheet("Detail")
    expect((3..6).map { |r| sheet.font(r, 5).bold? }).to eq([ false, false, true, true ])
  end

  it "summarizes rows compared, mismatches and totals per column" do
    rows = sheet_rows(book.sheet("Summary"))
    expect(rows).to eq([
      [ "Column", "Rows compared", "Mismatches", "System total", "Spreadsheet total", "Difference" ],
      [ "BASIC", 2, 0, 70_000, 70_000.5, -0.5 ], [ "GROSS", 2, 0, 90_000, 90_000, 0 ],
      [ "NET", 2, 1, 83_000, 82_990, 10 ], [ "DEDUCTIONS", 2, 1, 7_000, 2_000, 5_000 ]
    ])
    expect((2..5).map { |r| book.sheet("Summary").font(r, 3).bold? }).to eq([ false, false, true, true ])
  end

  it "needs an employee_code column" do
    path = upload([ [ "code", "BASIC" ], [ "E001", 1 ] ])
    expect { described_class.xlsx(run:, entries: run.payroll_entries, file_path: path) }
      .to raise_error(ApplicationService::Invalid, "The first row needs an employee_code column")
  end
end
