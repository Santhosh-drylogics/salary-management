# frozen_string_literal: true

# Users only ever see their own generated files.
class ExportFilePolicy < ApplicationPolicy
  def index? = true
  def show? = record.is_a?(ExportFile) && record.requested_by_id == user.id
  def download? = show?
  def destroy? = show?

  def create?
    case record
    when :payroll_register_xlsx then can?("payroll.read")
    when :bulk_breakdown_xlsx, :bulk_breakdown_pdf then can?("salaries.read")
    else false
    end
  end

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(requested_by_id: user.id)
  end
end
