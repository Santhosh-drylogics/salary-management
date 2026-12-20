# frozen_string_literal: true

module AccessControl
  # Resolves which employees a user may see, based on organizational access
  # scopes. Scopes are independent of roles: roles say WHAT a user may do,
  # scopes say to WHICH employees it applies.
  #
  # Semantics:
  # * organization.access_all permission → every employee.
  # * department scopes (if any) form an allow-list of departments.
  # * country scopes (if any) form an allow-list of countries.
  # * When both kinds exist an employee must match both (intersection).
  # * No scopes and no org-wide permission → nothing (default deny).
  class ScopeResolver
    def initialize(user)
      @user = user
    end

    def org_wide?
      @user.org_wide?
    end

    def employees(relation = Employee.all)
      return relation if org_wide?
      return relation.none if department_ids.empty? && country_codes.empty?

      relation = relation.where(department_id: department_ids) if department_ids.any?
      relation = relation.where(country_code: country_codes) if country_codes.any?
      relation
    end

    # Any relation with an employee_id column (compensations, tax
    # declarations, payroll entries and inputs).
    def employee_records(relation)
      return relation if org_wide?

      relation.where(employee_id: employees.select(:id))
    end

    def covers?(employee)
      return false if employee.nil?
      return true if org_wide?
      return false if department_ids.empty? && country_codes.empty?

      (department_ids.empty? || department_ids.include?(employee.department_id)) &&
        (country_codes.empty? || country_codes.include?(employee.country_code))
    end

    def department_ids
      @department_ids ||= scopes.select(&:department?).map(&:department_id)
    end

    def country_codes
      @country_codes ||= scopes.select(&:country?).map(&:country_code)
    end

    private

    def scopes
      @scopes ||= @user.access_scopes.to_a
    end
  end
end
