# frozen_string_literal: true

class DepartmentPolicy < ApplicationPolicy
  def index? = can?("employees.read") || can?("departments.manage")
  def show? = index?
  def create? = can?("departments.manage")
  def update? = can?("departments.manage")
  def destroy? = can?("departments.manage")

  class Scope < ApplicationPolicy::Scope
    def resolve
      DepartmentPolicy.new(user, scope).index? ? scope.all : scope.none
    end
  end
end
