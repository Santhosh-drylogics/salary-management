# Builders for service specs that need payroll runs, entries and line items
# in the test database without running the compute jobs.
module ServicesPayrollHelpers
  def payroll_run!(period: Date.new(2026, 4, 1), status: "draft", prepared_by: nil, rule_set: nil, **attrs)
    PayrollRun.create!(period:, status:, statutory_rule_set: rule_set || PayrollFixtures.rule_set!,
                       prepared_by: prepared_by || create(:user), **attrs)
  end

  # lines: [{ component_code:, name:, kind:, amount:, display_order: }]
  def payroll_entry!(run, employee, status: "ok", gross: 0, deductions: 0, net: 0, employer_cost: 0, paid_days: 30,
                     lop_days: 0, snapshot: {}, lines: [])
    entry = run.payroll_entries.create!(employee:, status:, gross:, total_deductions: deductions, net_pay: net,
                                        employer_cost:, paid_days:, lop_days:, snapshot:, trace: [])
    lines.each { |l| entry.payroll_line_items.create!({ taxable: false, display_order: 100 }.merge(l)) }
    entry
  end

  # Entries can't be written once a run is approved (DB trigger), so add them first.
  def approve_run!(run, approver: nil)
    run.update!(status: "approved", approved_by: approver || create(:user), approved_at: Time.current)
    run
  end

  def line_item(code, name, kind, amount, order = 100)
    { component_code: code, name:, kind:, amount:, display_order: order }
  end

  def xlsx_book(data)
    file = Tempfile.new([ "svc", ".xlsx" ], binmode: true)
    file.write(data)
    file.flush
    Roo::Excelx.new(file.path)
  end

  def sheet_rows(sheet) = (1..sheet.last_row.to_i).map { |n| sheet.row(n) }

  # roo can't read formulas without a cached value, so read the sheet XML.
  def sheet_xml(data, index = 1)
    Zip::InputStream.open(StringIO.new(data)) do |io|
      while (entry = io.get_next_entry)
        return io.read if entry.name == "xl/worksheets/sheet#{index}.xml"
      end
    end
  end

  def pdf_text(data) = PDF::Reader.new(StringIO.new(data)).pages.map(&:text).join("\n")
end

RSpec.configure do |config|
  config.include ServicesPayrollHelpers, file_path: %r{/spec/services/}
end
