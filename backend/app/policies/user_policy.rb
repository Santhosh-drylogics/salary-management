# frozen_string_literal: true

class UserPolicy < ApplicationPolicy
  def index? = can?("users.manage")
  def show? = index?
  def create? = index?
  def update? = index?
  def destroy? = index? && record != user

  # Assigning roles is privilege-sensitive: a users.manage holder may only
  # hand out roles whose permissions they hold themselves, preventing
  # escalation (e.g. HR Admin granting Super Admin / roles.manage).
  def assign_roles?(roles)
    index? && roles.all? { |role| role.permissions.all? { |p| can?(p.key) } }
  end

  class Scope < ApplicationPolicy::Scope
    def resolve = user.permission?("users.manage") ? scope.all : scope.none
  end
end
