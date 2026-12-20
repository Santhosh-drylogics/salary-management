# frozen_string_literal: true

class RolePolicy < ApplicationPolicy
  # users.manage holders need to see roles to assign them.
  def index? = can?("roles.manage") || can?("users.manage")
  def show? = index?
  def update? = can?("roles.manage")

  class Scope < ApplicationPolicy::Scope
    def resolve = RolePolicy.new(user, Role).index? ? scope.all : scope.none
  end
end
