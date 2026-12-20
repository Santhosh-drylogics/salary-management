# frozen_string_literal: true

module Exports
  # Compares a payroll run with the figures from HR's spreadsheet for the
  # same month. Input .xlsx: first sheet, header row with `employee_code`
  # and any of the component codes (BASIC, HRA, PF_EE, …) plus GROSS, NET.
  # Output .xlsx: system vs spreadsheet per employee and column, differences
  # above ₹1 highlighted, and a summary per column.
  class Reconciliation
    TOLERANCE = BigDecimal("1")
    TOTAL_COLUMNS = { "GROSS" => :gross, "DEDUCTIONS" => :total_deductions, "NET" => :net_pay }.freeze

    def self.xlsx(run:, entries:, file_path:) = new(run, entries, file_path).xlsx

    def initialize(run, entries, file_path)
      @run = run
      @entries = entries.includes(:payroll_line_items, :employee).index_by { |e| e.employee.employee_code }
      @sheet = Roo::Excelx.new(file_path).sheet(0)
    end

    def xlsx
      header = @sheet.row(1).map { |h| h.to_s.strip.upcase }
      code_index = header.index("EMPLOYEE_CODE") || raise(ApplicationService::Invalid, "The first row needs an employee_code column")
      columns = header.each_with_index.reject { |h, i| i == code_index || h.blank? }
      diffs = Hash.new { |h, k| h[k] = { compared: 0, mismatched: 0, system: BigDecimal(0), excel: BigDecimal(0) } }

      package = Axlsx::Package.new
      wb = package.workbook
      s = Formats.styles(wb)
      wb.add_worksheet(name: "Detail") do |ws|
        ws.add_row [ "Reconciliation – #{@run.label}" ], style: s[:title]
        ws.add_row [ "Employee code", "Column", "System", "Spreadsheet", "Difference" ], style: s[:head]
        (2..@sheet.last_row.to_i).each do |n|
          row = @sheet.row(n)
          code = row[code_index].to_s.strip
          next if code.empty?

          entry = @entries[code]
          if entry.nil?
            ws.add_row [ code, "—", nil, nil, nil ]
            ws.add_row [ "", "Not in this run (or outside your access scope)" ], style: [ nil, s[:warn] ]
            next
          end
          columns.each do |name, i|
            excel = BigDecimal(row[i].to_s.presence || "0")
            system = system_value(entry, name)
            diff = system - excel
            stats = diffs[name]
            stats[:compared] += 1
            stats[:system] += system
            stats[:excel] += excel
            bad = diff.abs > TOLERANCE
            stats[:mismatched] += 1 if bad
            ws.add_row [ code, name, system.to_f, excel.to_f, diff.to_f ],
                       style: [ nil, nil, s[:money], s[:money], bad ? s[:diff] : s[:money] ], types: %i[string string float float float]
          end
        end
        ws.column_widths 16, 16, 16, 16, 16
      end
      wb.add_worksheet(name: "Summary") do |ws|
        ws.add_row [ "Column", "Rows compared", "Mismatches", "System total", "Spreadsheet total", "Difference" ], style: s[:head]
        diffs.each do |name, st|
          ws.add_row [ name, st[:compared], st[:mismatched], st[:system].to_f, st[:excel].to_f, (st[:system] - st[:excel]).to_f ],
                     style: [ nil, nil, st[:mismatched].positive? ? s[:warn] : nil, s[:money], s[:money], s[:money] ],
                     types: %i[string integer integer float float float]
        end
        ws.column_widths 16, 14, 12, 18, 18, 18
      end
      package.to_stream.read
    end

    private

    def system_value(entry, column)
      return entry.public_send(TOTAL_COLUMNS[column]) if TOTAL_COLUMNS.key?(column)

      entry.payroll_line_items.select { |l| l.component_code == column }.sum(BigDecimal(0), &:amount)
    end
  end
end
