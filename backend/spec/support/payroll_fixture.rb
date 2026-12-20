# Salary components, an India structure and the active FY 2026-27 rule set.
module PayrollFixtures
  RULES_PATH = Rails.root.join("config/statutory/india_fy2026_27.json")

  def self.rules_params = JSON.parse(File.read(RULES_PATH))
  def self.rules = Payroll::Rules.new(rules_params)

  COMPONENTS = [
    [ "BASIC", "Basic", "earning", nil, true, 10 ], [ "HRA", "House Rent Allowance", "earning", nil, false, 20 ],
    [ "CONV", "Conveyance", "earning", nil, false, 30 ], [ "SPECIAL", "Special Allowance", "earning", nil, false, 90 ],
    [ "US_BASE", "Base Salary", "earning", nil, false, 10 ],
    [ "PF_EE", "Provident Fund (employee)", "deduction", "pf_employee", false, 500 ],
    [ "ESI_EE", "ESI (employee)", "deduction", "esi_employee", false, 510 ],
    [ "PT", "Professional Tax", "deduction", "pt", false, 520 ], [ "TDS", "Income Tax (TDS)", "deduction", "tds", false, 530 ],
    [ "PF_ER", "Provident Fund (employer)", "employer_contribution", "pf_employer", false, 600 ],
    [ "ESI_ER", "ESI (employer)", "employer_contribution", "esi_employer", false, 610 ],
    [ "GRATUITY", "Gratuity", "employer_contribution", "gratuity", false, 620 ]
  ].freeze

  def self.component(code)
    row = COMPONENTS.find { |c| c[0] == code } or raise "unknown component #{code}"
    SalaryComponent.find_or_create_by!(code:) do |c|
      _, c.name, c.kind, c.statutory_code, c.pf_wage, c.display_order = row
      c.taxable = row[2] == "earning"
      c.esi_wage = row[2] == "earning" && code != "US_BASE"
    end
  end

  def self.all_components! = COMPONENTS.each { |row| component(row[0]) }

  # BASIC 40% of CTC, HRA 50% of BASIC, CONV ₹1,600 a month, SPECIAL balancing.
  def self.standard_structure!(name: "Standard India")
    all_components!
    SalaryStructure.find_by(name:, active: true) || SalaryStructure.new(name:, country_code: "IN").tap do |s|
      s.structure_components.build(salary_component: component("BASIC"), calc_type: "percent_of_ctc", value: 40, position: 0)
      s.structure_components.build(salary_component: component("HRA"), calc_type: "percent_of_component", value: 50,
                                   base_component: component("BASIC"), position: 1)
      s.structure_components.build(salary_component: component("CONV"), calc_type: "fixed", value: 1600, position: 2)
      s.structure_components.build(salary_component: component("SPECIAL"), calc_type: "balancing", value: 0, position: 3)
      s.save!
    end
  end

  def self.rule_set!(financial_year: "2026-27")
    StatutoryRuleSet.find_by(financial_year:, status: "active") ||
      StatutoryRuleSet.create!(country_code: "IN", financial_year:, version: 1, status: "active", params: rules_params)
  end

  # Engine-level structure hash (no database).
  def self.engine_structure(includes_er: true)
    comp = ->(code, pf: false, order: 10) { { code:, name: code, kind: "earning", taxable: true, prorate_on_lop: true, pf_wage: pf, esi_wage: true, display_order: order } }
    { name: "Std", version: 1, ctc_includes_employer_contributions: includes_er, components: [
      { component: comp.("BASIC", pf: true), calc_type: "percent_of_ctc", value: 40 },
      { component: comp.("HRA", order: 20), calc_type: "percent_of_component", value: 50, base_code: "BASIC" },
      { component: comp.("CONV", order: 30), calc_type: "fixed", value: 1600 },
      { component: comp.("SPECIAL", order: 90), calc_type: "balancing", value: 0 }
    ] }
  end
end

RSpec.shared_context "payroll setup" do
  let!(:rule_set) { PayrollFixtures.rule_set! }
  let!(:structure) { PayrollFixtures.standard_structure! }
end
