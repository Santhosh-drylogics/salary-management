# frozen_string_literal: true

module Breakdowns
  # Annual salary statement (breakdown + estimated deductions) for an
  # employee at a CTC and structure, using the rule set in force on `date`.
  class Statement
    def self.call(...) = new(...).call

    def initialize(employee:, annual_ctc:, structure:, date: Date.current)
      @employee = employee
      @annual_ctc = annual_ctc
      @structure = structure
      @date = date
    end

    def call
      raise Payroll::Error, "A salary structure is needed for a breakdown" if @structure.nil?

      rules = PayrollSettings.rules_for(@date)
      components = PayrollSettings.statutory_components
      breakdown = PayrollSettings.breakdown(structure: @structure, annual_ctc: @annual_ctc, employee: @employee, rules:,
                                            components:)
      declaration = @employee.tax_declarations.find_by(financial_year: India.financial_year(@date))
      Payroll::AnnualStatement.call(breakdown:, rules:, employee: PayrollSettings.employee_data(@employee),
                                    declaration: declaration&.as_engine_data, statutory_components: components)
    end

    def self.for_compensation(compensation)
      date = [ compensation.effective_from, Date.current ].max
      call(employee: compensation.employee, annual_ctc: compensation.annual_ctc, structure: compensation.salary_structure, date:)
    end
  end
end
