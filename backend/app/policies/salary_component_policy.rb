# frozen_string_literal: true

class SalaryComponentPolicy < ApplicationPolicy
  def index? = can?("salaries.read") || can?("salary_components.manage") || can?("salary_structures.manage")
  def show? = index?
  def create? = can?("salary_components.manage")
  def update? = create?
  def destroy? = create?

  class Scope < ApplicationPolicy::Scope
    def resolve = SalaryComponentPolicy.new(user, SalaryComponent).index? ? scope.all : scope.none
  end
end
