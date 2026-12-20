# frozen_string_literal: true

class SalaryStructurePolicy < ApplicationPolicy
  def index? = can?("salaries.read") || can?("salary_structures.manage")
  def show? = index?
  def create? = can?("salary_structures.manage")
  def update? = create?
  def destroy? = create?
  def preview? = can?("salary_structures.manage") || can?("salaries.create")

  class Scope < ApplicationPolicy::Scope
    def resolve = SalaryStructurePolicy.new(user, SalaryStructure).index? ? scope.all : scope.none
  end
end
