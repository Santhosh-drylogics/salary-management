# frozen_string_literal: true

class DepartmentPolicy < ReferenceDataPolicy
  def manage_permission = "departments.manage"
end
