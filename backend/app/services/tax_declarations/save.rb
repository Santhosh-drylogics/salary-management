# frozen_string_literal: true

module TaxDeclarations
  # HR enters an employee's regime and declarations for a financial year.
  class Save < ApplicationService
    def initialize(actor:, employee:, financial_year:, attributes:)
      @actor = actor
      @employee = employee
      @financial_year = financial_year
      @attributes = attributes.to_h.symbolize_keys.slice(:regime, :items, :monthly_rent, :metro_city)
    end

    def call
      declaration = TaxDeclaration.find_by(employee: @employee, financial_year: @financial_year) ||
                    TaxDeclaration.new(employee: @employee, financial_year: @financial_year)
      authorize!(@actor, declaration, declaration.persisted? ? :update? : :create?, action: "tax_declaration.save")
      before = declaration.slice(:regime, :items, :monthly_rent, :metro_city).transform_values(&:as_json)
      declaration.assign_attributes(@attributes.merge(entered_by: @actor))
      declaration.items = declaration.items.to_h.transform_values(&:to_s).reject { |_, v| v.blank? }
      validate_categories!(declaration)
      TaxDeclaration.transaction do
        declaration.save!
        # Keep the employee's default regime in line with the current year's choice.
        @employee.update!(tax_regime: declaration.regime) if @financial_year == India.financial_year(Date.current)
        AuditLogger.log(action: "tax_declaration.save", actor: @actor, resource: declaration,
                        metadata: { employee_id: @employee.id, financial_year: @financial_year, before:,
                                    after: declaration.slice(:regime, :items, :monthly_rent, :metro_city).transform_values(&:as_json) })
      end
      declaration
    end

    private

    def validate_categories!(declaration)
      rule_set = StatutoryRuleSet.where(financial_year: @financial_year).active.first || PayrollSettings.rule_set_for(Date.current)
      allowed = rule_set&.params&.dig("income_tax", "declaration_categories")&.keys || []
      unknown = declaration.items.keys - allowed
      return if unknown.empty?

      declaration.errors.add(:items, "unknown categories: #{unknown.join(', ')}")
      raise ActiveRecord::RecordInvalid, declaration
    end
  end
end
