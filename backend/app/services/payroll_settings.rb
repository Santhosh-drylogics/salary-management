# frozen_string_literal: true

# Bridges the database and the pure Payroll engine: which statutory rule set
# applies on a date, and the names/codes of statutory components.
module PayrollSettings
  module_function

  def rule_set_for(date)
    StatutoryRuleSet.active_for(date) ||
      StatutoryRuleSet.active.where(country_code: "IN").order(financial_year: :desc).first
  end

  def rule_set_for!(date)
    rule_set_for(date) || raise(Payroll::Error, "No active statutory rule set for FY #{India.financial_year(date)}")
  end

  def rules_for(date) = Payroll::Rules.new(rule_set_for!(date).params)

  def statutory_components
    SalaryComponent.where.not(statutory_code: nil).to_h do |c|
      [ c.statutory_code, { code: c.code, name: c.name, display_order: c.display_order } ]
    end
  end

  def employee_data(employee)
    {
      id: employee.id, code: employee.employee_code, name: employee.full_name, work_state: employee.work_state,
      tax_regime: employee.tax_regime, pf_opted_out: employee.pf_opted_out,
      date_of_joining: employee.date_of_joining, date_of_leaving: employee.date_of_leaving
    }
  end

  def breakdown(structure:, annual_ctc:, employee:, rules:, components: statutory_components)
    Payroll::Breakdown.call(structure: structure.as_engine_data, annual_ctc:, rules:,
                            pf_applicable: !employee.pf_opted_out, statutory_components: components)
  end
end
