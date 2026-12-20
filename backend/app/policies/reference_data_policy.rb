# frozen_string_literal: true

# Reference data (departments, designations): anyone who can read employees
# can list it, and only holders of the model's manage permission can change it.
# A subclass names that permission:
#
#   class DepartmentPolicy < ReferenceDataPolicy
#     def manage_permission = "departments.manage"
#   end
class ReferenceDataPolicy < ApplicationPolicy
  def index? = can?("employees.read") || can?(manage_permission)
  def show? = index?
  def create? = can?(manage_permission)
  def update? = create?
  def destroy? = create?

  def manage_permission = raise(NotImplementedError, "#{self.class} must name its manage permission")

  class Scope < ApplicationPolicy::Scope
    def resolve = Pundit.policy!(user, scope).index? ? scope.all : scope.none
  end
end
