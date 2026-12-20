# frozen_string_literal: true

require "zip"

module Exports
  # Salary breakdowns for many employees: one .xlsx with a sheet per
  # employee (plus an index sheet), or a .zip with one PDF per employee.
  # Employees without an approved compensation and structure are listed as
  # skipped.
  class BulkBreakdown
    Result = Data.define(:data, :filename, :content_type, :row_count)

    def self.call(employees:, format:) = new(employees, format).call

    def initialize(employees, format)
      @employees = employees.includes(:department, :designation, :tax_declarations,
                                      compensations: { salary_structure: { structure_components: %i[salary_component base_component] } })
                            .order(:employee_code)
      @format = format
    end

    def call
      items = []
      skipped = []
      # Not find_each: it walks by primary key and would drop the employee-code order.
      # Every statement is held in memory for the file anyway.
      @employees.each do |employee|
        comp = employee.current_compensation
        if comp&.salary_structure.nil?
          skipped << [ employee, comp ? "no salary structure" : "no approved compensation" ]
          next
        end
        items << [ employee, comp, Breakdowns::Statement.for_compensation(comp) ]
      rescue Payroll::Error => e
        skipped << [ employee, e.message ]
      end
      stamp = Date.current.iso8601
      if @format == "pdf"
        Result.new(data: zip(items, skipped), filename: "salary-breakdowns-#{stamp}.zip", content_type: "application/zip",
                   row_count: items.size)
      else
        Result.new(data: workbook(items, skipped), filename: "salary-breakdowns-#{stamp}.xlsx",
                   content_type: Mime[:xlsx].to_s, row_count: items.size)
      end
    end

    private

    def workbook(items, skipped)
      package = Axlsx::Package.new
      wb = package.workbook
      s = Formats.styles(wb)
      wb.add_worksheet(name: "Index") do |ws|
        ws.add_row [ "Salary breakdowns" ], style: s[:title]
        ws.add_row [ "Employee code", "Name", "Department", "Annual CTC", "Monthly gross", "Monthly net (est.)", "Note" ], style: s[:head]
        items.each do |e, _, st|
          ws.add_row [ e.employee_code, e.full_name, e.department.name, st.annual_ctc.to_f, st.totals[:gross][:monthly].to_f,
                       st.totals[:net_pay][:monthly].to_f, "" ],
                     style: [ nil, nil, nil, s[:money], s[:money], s[:money], nil ], types: %i[string string string float float float string]
        end
        skipped.each { |e, why| ws.add_row [ e.employee_code, e.full_name, e.department.name, nil, nil, nil, "Skipped: #{why}" ] }
        ws.column_widths 14, 26, 20, 16, 16, 16, 30
      end
      book = BreakdownWorkbook.new(wb)
      items.each { |e, comp, st| book.add(employee: e, compensation: comp, statement: st, sheet: e.employee_code) }
      package.to_stream.read
    end

    def zip(items, skipped)
      buffer = Zip::OutputStream.write_buffer do |zip|
        items.each do |e, comp, st|
          zip.put_next_entry("#{Formats.filename(e.employee_code)}-salary-breakdown.pdf")
          zip.write BreakdownPdf.render(employee: e, compensation: comp, statement: st)
        end
        if skipped.any?
          zip.put_next_entry("skipped.txt")
          zip.write(skipped.map { |e, why| "#{e.employee_code}\t#{e.full_name}\t#{why}" }.join("\n"))
        end
      end
      buffer.string
    end
  end
end
