# frozen_string_literal: true

module Payroll
  # Names, codes and display order of the statutory lines. The application
  # passes the values configured in the salary component master; these
  # defaults keep the engine usable on its own (and in specs).
  module StatutoryComponents
    DEFAULTS = {
      "pf_employee" => { code: "PF_EE", name: "Provident Fund (employee)", display_order: 500 },
      "esi_employee" => { code: "ESI_EE", name: "ESI (employee)", display_order: 510 },
      "pt" => { code: "PT", name: "Professional Tax", display_order: 520 },
      "tds" => { code: "TDS", name: "Income Tax (TDS)", display_order: 530 },
      "pf_employer" => { code: "PF_ER", name: "Provident Fund (employer)", display_order: 600 },
      "esi_employer" => { code: "ESI_ER", name: "ESI (employer)", display_order: 610 },
      "gratuity" => { code: "GRATUITY", name: "Gratuity", display_order: 620 }
    }.freeze

    KIND = {
      "pf_employee" => "deduction", "esi_employee" => "deduction", "pt" => "deduction", "tds" => "deduction",
      "pf_employer" => "employer_contribution", "esi_employer" => "employer_contribution",
      "gratuity" => "employer_contribution"
    }.freeze

    module_function

    def line(statutory_code, amount, overrides = {})
      meta = DEFAULTS.fetch(statutory_code).merge((overrides[statutory_code] || {}).compact.symbolize_keys)
      Line.build(code: meta[:code], name: meta[:name], kind: KIND.fetch(statutory_code), amount:,
                 display_order: meta[:display_order])
    end
  end
end
