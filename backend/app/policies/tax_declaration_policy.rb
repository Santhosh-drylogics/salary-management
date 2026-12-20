# frozen_string_literal: true

class TaxDeclarationPolicy < ApplicationPolicy
  def index? = can?("tax_declarations.read")
  def show? = index? && in_scope?
  def create? = can?("tax_declarations.manage") && in_scope?
  def update? = create?

  private

  def in_scope? = record.is_a?(TaxDeclaration) && scopes.covers?(record.employee)

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.permission?("tax_declarations.read")

      user.access_scope_resolver.employee_records(scope)
    end
  end
end
