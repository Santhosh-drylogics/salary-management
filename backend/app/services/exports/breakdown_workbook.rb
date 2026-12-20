# frozen_string_literal: true

module Exports
  # Writes one employee's salary breakdown sheet (and optionally a tax
  # working sheet) into a caxlsx workbook. Totals are Excel formulas.
  class BreakdownWorkbook
    TOTAL_LABELS = {
      "earning" => "Gross salary", "employer_contribution" => "Total employer contributions",
      "deduction" => "Total deductions (estimated)"
    }.freeze

    def self.xlsx(employee:, compensation:, statement:)
      package = Axlsx::Package.new
      new(package.workbook).add(employee:, compensation:, statement:, sheet: "Salary breakdown", tax_sheet: true)
      package.to_stream.read
    end

    def initialize(workbook)
      @wb = workbook
      @s = Formats.styles(workbook)
    end

    def add(employee:, compensation:, statement:, sheet:, tax_sheet: false)
      @wb.add_worksheet(name: Formats.sheet_name(sheet)) do |ws|
        header(ws, employee, compensation, statement)
        ws.add_row [ "Component", "Code", "Monthly", "Annual" ], style: @s[:head]
        refs = {}
        %w[earning employer_contribution deduction].each do |kind|
          rows = statement.section(kind)
          next if rows.empty?

          ws.add_row [ Formats::KIND_TITLES[kind] ], style: @s[:section]
          first = ws.rows.size + 1
          rows.each do |r|
            ws.add_row [ r.name, r.code, r.monthly.to_f, r.annual.to_f ],
                       style: [ nil, @s[:label], @s[:money], @s[:money] ], types: %i[string string float float]
          end
          last = ws.rows.size
          ws.add_row [ TOTAL_LABELS[kind], "", "=SUM(C#{first}:C#{last})", "=SUM(D#{first}:D#{last})" ],
                     style: [ @s[:bold], nil, @s[:money_bold], @s[:money_bold] ], escape_formulas: false
          refs[kind] = ws.rows.size
        end
        gross = refs.fetch("earning")
        er = refs["employer_contribution"]
        ded = refs["deduction"]
        ws.add_row []
        ws.add_row [ "Cost to company (CTC)", "", "=C#{gross}#{"+C#{er}" if er}", "=D#{gross}#{"+D#{er}" if er}" ],
                   style: [ @s[:bold], nil, @s[:total], @s[:total] ], escape_formulas: false
        ws.add_row [ "Net take-home (estimated)", "", "=C#{gross}#{"-C#{ded}" if ded}", "=D#{gross}#{"-D#{ded}" if ded}" ],
                   style: [ @s[:bold], nil, @s[:total], @s[:total] ], escape_formulas: false
        ws.add_row []
        ws.add_row [ "Deductions are estimates for a full year at this salary (statutory rule set in force; income " \
                     "tax projected on the declared regime)." ], style: @s[:label]
        ws.column_widths 44, 14, 18, 18
      end
      tax(statement, "#{sheet[0, 20]} tax") if tax_sheet
      self
    end

    private

    def header(ws, employee, compensation, statement)
      ws.add_row [ "Salary breakdown" ], style: @s[:title]
      ws.add_row [ "Statutory values not yet verified by Finance – for review only" ], style: @s[:warn] if statement.unverified
      structure = compensation&.salary_structure
      [
        [ "Employee", "#{employee.full_name} (#{employee.employee_code})" ],
        [ "Department", "#{employee.department.name} · #{employee.designation.name}" ],
        [ "Annual CTC", statement.annual_ctc.to_f ],
        [ "Effective from", compensation&.effective_from&.to_s || "preview" ],
        [ "Structure", structure ? "#{structure.name} v#{structure.version}" : "" ],
        [ "Tax regime", statement.tax[:regime].to_s.capitalize ],
        [ "Generated", "#{Time.current.strftime('%d %b %Y %H:%M')} by #{Formats::APP_NAME}" ]
      ].each do |label, value|
        money = value.is_a?(Float)
        ws.add_row [ label, value ], style: [ @s[:label], money ? @s[:money_bold] : @s[:bold] ],
                                     types: [ :string, money ? :float : :string ]
      end
      ws.add_row []
    end

    def tax(statement, name)
      t = statement.tax
      @wb.add_worksheet(name: Formats.sheet_name(name)) do |ws|
        ws.add_row [ "Income tax working (#{t[:regime]} regime, estimated)" ], style: @s[:title]
        ws.add_row [ "Projected taxable salary", t[:projected][:taxable].to_f ], style: [ nil, @s[:money] ], types: %i[string float]
        t[:deductions].each do |d|
          ws.add_row [ "less #{d[:label]}", -d[:amount].to_f ], style: [ nil, @s[:money] ], types: %i[string float]
        end
        ws.add_row [ "Taxable income", t[:taxable_income].to_f ], style: [ @s[:bold], @s[:money_bold] ], types: %i[string float]
        ws.add_row [ "Annual tax incl. cess", t[:annual_tax].to_f ], style: [ @s[:bold], @s[:total] ], types: %i[string float]
        ws.column_widths 44, 18
      end
    end
  end
end
