# frozen_string_literal: true

require "prawn"
require "prawn/table"

module Exports
  # PDF salary breakdown and payslip (shared layout). Prawn's built-in
  # fonts have no ₹ glyph, so amounts are labelled INR.
  class BreakdownPdf
    GREEN = "007867"
    GREY = "637381"

    def self.render(employee:, compensation:, statement:)
      build("Salary breakdown – #{employee.employee_code}") { |doc| doc.breakdown(employee, compensation, statement) }
    end

    def self.payslip(entry)
      build("Payslip – #{entry.employee.employee_code}") { |doc| doc.payslip(entry) }
    end

    def self.build(title)
      pdf = Prawn::Document.new(page_size: "A4", margin: 40, info: { Title: title, Creator: Formats::APP_NAME })
      yield new(pdf)
      pdf.render
    end

    def initialize(pdf)
      @pdf = pdf
      @pdf.font "Helvetica"
      @pdf.font_size 9.5
    end

    def breakdown(employee, compensation, statement)
      title("Salary breakdown", employee)
      warn_unverified if statement.unverified
      structure = compensation&.salary_structure
      facts([
        [ "Annual CTC (INR)", Formats.inr(statement.annual_ctc) ],
        [ "Effective from", compensation&.effective_from&.strftime("%d %b %Y") || "Preview" ],
        [ "Structure", structure ? "#{structure.name} v#{structure.version}" : "-" ],
        [ "Tax regime", statement.tax[:regime].to_s.capitalize ]
      ])
      rows = [ [ "Component", "Monthly (INR)", "Annual (INR)" ] ]
      sections = []
      %w[earning employer_contribution deduction].each do |kind|
        items = statement.section(kind)
        next if items.empty?

        sections << rows.size
        rows << [ { content: Formats::KIND_TITLES[kind], colspan: 3 } ]
        items.each { |r| rows << [ r.name, Formats.inr(r.monthly), Formats.inr(r.annual) ] }
      end
      t = statement.totals
      totals_from = rows.size
      { gross: "Gross salary", ctc: "Cost to company (CTC)", deductions: "Total deductions (estimated)",
        net_pay: "Net take-home (estimated)" }.each do |key, label|
        rows << [ label, Formats.inr(t[key][:monthly]), Formats.inr(t[key][:annual]) ]
      end
      table(rows, sections:, totals_from:)
      @pdf.move_down 10
      tax_working(statement.tax)
      @pdf.move_down 6
      @pdf.text "Deductions are estimates for a full year at this salary, using the statutory rule set in force.",
                color: GREY, size: 8
      footer
    end

    def payslip(entry)
      run = entry.payroll_run
      title("Payslip – #{run.label}", entry.employee)
      warn_unverified if entry.snapshot["rules_unverified"]
      facts([
        [ "Paid days", entry.paid_days.to_s("F") ], [ "LOP days", entry.lop_days.to_s("F") ],
        [ "Tax regime", entry.snapshot.dig("tax", "regime").to_s.capitalize ], [ "Status", run.approved? ? "Final" : "Draft" ]
      ])
      rows = [ [ "Component", "", "Amount (INR)" ] ]
      sections = []
      grouped = entry.payroll_line_items.group_by(&:kind)
      %w[earning deduction employer_contribution].each do |kind|
        lines = grouped[kind]
        next if lines.blank?

        sections << rows.size
        rows << [ { content: Formats::KIND_TITLES[kind], colspan: 3 } ]
        lines.each { |l| rows << [ l.name, "", Formats.inr(l.amount) ] }
      end
      totals_from = rows.size
      rows << [ "Gross pay", "", Formats.inr(entry.gross) ]
      rows << [ "Total deductions", "", Formats.inr(entry.total_deductions) ]
      rows << [ "Net pay", "", Formats.inr(entry.net_pay) ]
      table(rows, sections:, totals_from:)
      footer
    end

    private

    def title(text, employee)
      @pdf.text Formats::APP_NAME, color: GREEN, style: :bold, size: 10
      @pdf.text text, size: 18, style: :bold
      @pdf.move_down 4
      @pdf.text "#{employee.full_name} · #{employee.employee_code}", size: 11
      @pdf.text "#{employee.department.name} · #{employee.designation.name}", color: GREY
      @pdf.move_down 10
    end

    def warn_unverified
      @pdf.text "Statutory values not yet verified by Finance – for review only.", style: :bold, color: "B71D18"
      @pdf.move_down 6
    end

    def facts(pairs)
      @pdf.table([ pairs.map(&:first), pairs.map(&:last) ], width: @pdf.bounds.width,
                 cell_style: { borders: [], padding: [ 2, 4 ] }) do |t|
        t.row(0).text_color = GREY
        t.row(0).size = 8
        t.row(1).font_style = :bold
      end
      @pdf.move_down 12
    end

    def table(rows, sections:, totals_from:)
      @pdf.table(rows, header: true, width: @pdf.bounds.width, column_widths: { 1 => 110, 2 => 110 },
                 cell_style: { borders: [ :bottom ], border_color: "DFE3E8", padding: [ 5, 6 ] }) do |t|
        t.row(0).font_style = :bold
        t.row(0).background_color = "F4F6F8"
        t.columns(1..2).align = :right
        sections.each do |i|
          t.row(i).font_style = :bold
          t.row(i).text_color = GREEN
        end
        (totals_from...rows.size).each { |i| t.row(i).font_style = :bold }
        t.row(rows.size - 1).background_color = "C8FAD6"
      end
    end

    def tax_working(tax)
      @pdf.text "Income tax working (#{tax[:regime]} regime, estimated)", style: :bold
      lines = [ [ "Projected taxable salary", Formats.inr(tax[:projected][:taxable]) ] ]
      tax[:deductions].each { |d| lines << [ "less #{d[:label]}", Formats.inr(d[:amount]) ] }
      lines << [ "Taxable income", Formats.inr(tax[:taxable_income]) ]
      lines << [ "Annual tax incl. cess", Formats.inr(tax[:annual_tax]) ]
      @pdf.table(lines, width: 300, cell_style: { borders: [], padding: [ 2, 4 ] }) do |t|
        t.columns(1).align = :right
        t.row(lines.size - 1).font_style = :bold
      end
    end

    def footer
      @pdf.number_pages "Generated #{Time.current.strftime('%d %b %Y %H:%M')} by #{Formats::APP_NAME} · page <page> of <total>",
                        at: [ 0, -10 ], size: 7.5, color: GREY
    end
  end
end
