# frozen_string_literal: true

module Exports
  # Payroll register for a run: one row per employee with a column per
  # component, department subtotals, a grand total (SUBTOTAL so department
  # subtotals aren't double counted), a department summary sheet and a
  # statutory totals sheet. Only entries the requester may see are included.
  class PayrollRegister
    FIXED = [ "Employee code", "Name", "Department", "Designation", "State", "Paid days", "LOP days" ].freeze

    def self.xlsx(run:, entries:) = new(run, entries).xlsx

    def initialize(run, entries)
      @run = run
      @entries = entries.where(status: "ok").includes(:payroll_line_items, employee: %i[department designation])
                        .sort_by { |e| [ e.employee.department.name, e.employee.employee_code ] }
    end

    attr_reader :row_count

    def xlsx
      package = Axlsx::Package.new
      wb = package.workbook
      @s = Formats.styles(wb)
      columns = component_columns
      register(wb, columns)
      summary(wb)
      statutory(wb)
      @row_count = @entries.size
      package.to_stream.read
    end

    private

    def component_columns
      seen = {}
      @entries.each do |e|
        e.payroll_line_items.each { |l| seen[l.component_code] ||= { name: l.name, kind: l.kind, order: l.display_order } }
      end
      order = { "earning" => 0, "deduction" => 1, "employer_contribution" => 2 }
      seen.sort_by { |code, c| [ order[c[:kind]], c[:order], code ] }.group_by { |_, c| c[:kind] }
    end

    def register(wb, columns)
      earn = columns.fetch("earning", [])
      ded = columns.fetch("deduction", [])
      emp = columns.fetch("employer_contribution", [])
      headers = FIXED + earn.map { |_, c| c[:name] } + [ "Gross" ] + ded.map { |_, c| c[:name] } +
                [ "Total deductions", "Net pay" ] + emp.map { |_, c| c[:name] } + [ "Employer cost" ]
      money_from = FIXED.size - 2 # paid days onward are numeric
      wb.add_worksheet(name: "Register") do |ws|
        ws.add_row [ "Payroll register – #{@run.label}#{' (DRAFT)' unless @run.approved?}" ], style: @s[:title]
        ws.add_row [ "#{@entries.size} employees · generated #{Time.current.strftime('%d %b %Y %H:%M')}" ], style: @s[:label]
        ws.add_row headers, style: @s[:head]
        header_row = ws.rows.size
        styles = Array.new(money_from) + Array.new(headers.size - money_from, @s[:money])
        types = Array.new(money_from, :string) + Array.new(headers.size - money_from, :float)

        @entries.group_by { |e| e.employee.department.name }.each do |dept, entries|
          first = ws.rows.size + 1
          entries.each do |e|
            amounts = e.payroll_line_items.to_h { |l| [ l.component_code, l.amount.to_f ] }
            ws.add_row(
              [ e.employee.employee_code, e.employee.full_name, dept, e.employee.designation.name, e.employee.work_state.to_s,
                e.paid_days.to_f, e.lop_days.to_f ] +
              earn.map { |code, _| amounts[code] || 0 } + [ e.gross.to_f ] + ded.map { |code, _| amounts[code] || 0 } +
              [ e.total_deductions.to_f, e.net_pay.to_f ] + emp.map { |code, _| amounts[code] || 0 } + [ e.employer_cost.to_f ],
              style: styles, types:
            )
          end
          last = ws.rows.size
          ws.add_row [ "#{dept} subtotal" ] + Array.new(money_from - 1, "") +
                     (money_from...headers.size).map { |i| "=SUBTOTAL(9,#{col(i)}#{first}:#{col(i)}#{last})" },
                     style: [ @s[:bold] ] + Array.new(money_from - 1) + Array.new(headers.size - money_from, @s[:money_bold]), escape_formulas: false
        end
        data_end = ws.rows.size
        ws.add_row [ "Grand total" ] + Array.new(money_from - 1, "") +
                   (money_from...headers.size).map { |i| "=SUBTOTAL(9,#{col(i)}#{header_row + 1}:#{col(i)}#{data_end})" },
                   style: [ @s[:bold] ] + Array.new(money_from - 1) + Array.new(headers.size - money_from, @s[:total]), escape_formulas: false
        ws.sheet_view.pane do |pane|
          pane.top_left_cell = "C#{header_row + 1}"
          pane.state = :frozen
          pane.x_split = 2
          pane.y_split = header_row
        end
        ws.column_widths(*([ 14, 24, 18, 20, 7 ] + Array.new(headers.size - 5, 14)))
      end
    end

    def summary(wb)
      wb.add_worksheet(name: "Summary") do |ws|
        ws.add_row [ "Summary by department – #{@run.label}" ], style: @s[:title]
        ws.add_row [ "Department", "Employees", "Gross", "Deductions", "Net pay", "Employer cost" ], style: @s[:head]
        first = ws.rows.size + 1
        @entries.group_by { |e| e.employee.department.name }.each do |dept, es|
          ws.add_row [ dept, es.size, sum(es, :gross), sum(es, :total_deductions), sum(es, :net_pay), sum(es, :employer_cost) ],
                     style: [ nil, nil, @s[:money], @s[:money], @s[:money], @s[:money] ], types: %i[string integer float float float float]
        end
        last = ws.rows.size
        ws.add_row [ "Total", "=SUM(B#{first}:B#{last})" ] + %w[C D E F].map { |c| "=SUM(#{c}#{first}:#{c}#{last})" },
                   style: [ @s[:bold], @s[:bold], @s[:total], @s[:total], @s[:total], @s[:total] ], escape_formulas: false
        ws.column_widths 28, 12, 18, 18, 18, 18
      end
    end

    def statutory(wb)
      components = PayrollSettings.statutory_components
      code = ->(key) { (components[key] || Payroll::StatutoryComponents::DEFAULTS[key])[:code] }
      wb.add_worksheet(name: "Statutory") do |ws|
        ws.add_row [ "Statutory totals – #{@run.label}" ], style: @s[:title]
        ws.add_row [ "Item", "Employees", "Amount" ], style: @s[:head]
        pf_wage = @entries.sum { |e| BigDecimal(e.snapshot.dig("pf", "wage").to_s.presence || "0") }
        eps = @entries.sum { |e| BigDecimal(e.snapshot.dig("pf", "eps").to_s.presence || "0") }
        rows = [ [ "PF wages", count(code.call("pf_employee")), pf_wage ] ]
        rows += [ [ "PF employee", "pf_employee" ], [ "PF employer", "pf_employer" ] ].map { |label, key| line_row(label, code.call(key)) }
        rows << [ "of which EPS (pension)", count(code.call("pf_employer")), eps ]
        rows += [ [ "ESI employee", "esi_employee" ], [ "ESI employer", "esi_employer" ], [ "Income tax (TDS)", "tds" ] ]
                  .map { |label, key| line_row(label, code.call(key)) }
        rows.each { |r| ws.add_row [ r[0], r[1], r[2].to_f ], style: [ nil, nil, @s[:money] ], types: %i[string integer float] }
        ws.add_row []
        ws.add_row [ "Professional tax by state", "Employees", "Amount" ], style: @s[:head]
        @entries.group_by { |e| e.employee.work_state.presence || "—" }.sort.each do |state, es|
          lines = es.flat_map(&:payroll_line_items).select { |l| l.component_code == code.call("pt") }
          ws.add_row [ India::STATES.fetch(state, state), lines.size, lines.sum(&:amount).to_f ],
                     style: [ nil, nil, @s[:money] ], types: %i[string integer float]
        end
        ws.column_widths 30, 12, 18
      end
    end

    def line_row(label, code)
      lines = @entries.flat_map(&:payroll_line_items).select { |l| l.component_code == code }
      [ label, lines.size, lines.sum(BigDecimal(0), &:amount) ]
    end

    def count(code) = @entries.count { |e| e.payroll_line_items.any? { |l| l.component_code == code } }
    def sum(entries, attr) = entries.sum(BigDecimal(0), &attr).to_f

    def col(index)
      name = +""
      index += 1
      while index.positive?
        index, rem = (index - 1).divmod(26)
        name.prepend((65 + rem).chr)
      end
      name
    end
  end
end
