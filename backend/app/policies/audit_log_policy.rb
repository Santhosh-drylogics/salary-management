# frozen_string_literal: true

class AuditLogPolicy < ApplicationPolicy
  def index? = can?("audit_logs.read")
  def show? = index?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.permission?("audit_logs.read") ? scope.all : scope.none
  end
end
