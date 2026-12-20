# frozen_string_literal: true

class DesignationPolicy < ApplicationPolicy
  def index? = can?("employees.read") || can?("designations.manage")
  def show? = index?
  def create? = can?("designations.manage")
  def update? = can?("designations.manage")
  def destroy? = can?("designations.manage")

  class Scope < ApplicationPolicy::Scope
    def resolve
      DesignationPolicy.new(user, scope).index? ? scope.all : scope.none
    end
  end
end
