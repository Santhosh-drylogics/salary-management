# frozen_string_literal: true

module Exports
  # Shared spreadsheet/PDF formatting.
  module Formats
    # Indian digit grouping (12,34,567.00) in Excel.
    INR = '[>=10000000]##\,##\,##\,##0.00;[>=100000]##\,##\,##0.00;##,##0.00'
    KIND_TITLES = {
      "earning" => "Earnings", "employer_contribution" => "Employer contributions", "deduction" => "Deductions"
    }.freeze
    APP_NAME = "Salary Assessment"

    module_function

    def styles(workbook)
      s = workbook.styles
      {
        title: s.add_style(b: true, sz: 14),
        label: s.add_style(fg_color: "637381"),
        head: s.add_style(b: true, bg_color: "F4F6F8", border: { style: :thin, color: "DFE3E8", edges: [ :bottom ] }),
        money: s.add_style(format_code: INR),
        money_bold: s.add_style(format_code: INR, b: true),
        total: s.add_style(format_code: INR, b: true, bg_color: "C8FAD6"),
        bold: s.add_style(b: true),
        section: s.add_style(b: true, fg_color: "007867"),
        warn: s.add_style(fg_color: "B71D18", b: true),
        diff: s.add_style(format_code: INR, bg_color: "FFE9D5", fg_color: "B71D18", b: true),
        text: s.add_style(alignment: { wrap_text: true })
      }
    end

    # PDF number format with Indian grouping (Prawn's built-in fonts have no ₹ glyph).
    def inr(value)
      value = BigDecimal(value.to_s)
      whole, frac = format("%.2f", value.abs).split(".")
      last3 = whole[-3..] || whole
      rest = whole[0...-3].to_s
      grouped = rest.reverse.scan(/\d{1,2}/).join(",").reverse
      "#{'-' if value.negative?}#{grouped.empty? ? last3 : "#{grouped},#{last3}"}.#{frac}"
    end

    def sheet_name(text) = text.to_s.gsub(%r{[\[\]*?:/\\]}, "-")[0, 31]
    def filename(text) = text.to_s.gsub(/[^A-Za-z0-9._-]+/, "-")
  end
end
