# frozen_string_literal: true

# A payroll run covers the whole organization, so preparing and approving
# require organization-wide access. Viewing a run is allowed with
# payroll.read; its entries are then filtered by the viewer's scope.
class PayrollRunPolicy < ApplicationPolicy
  def index? = can?("payroll.read")
  def show? = index?
  def create? = can?("payroll.prepare") && user.org_wide?
  def compute? = create? && run? && !record.approved? && !record.computing?
  def destroy? = create? && run? && (record.draft? || record.failed? || record.computed?)
  # Maker-checker: whoever prepared (last computed) the run can't approve it.
  def approve? = can?("payroll.approve") && user.org_wide? && run? && record.computed? &&
                 record.prepared_by_id != user.id
  def edit_inputs? = can?("payroll.inputs") && run? && !record.approved? && !record.computing?
  def export? = index?
  def reconcile? = create?

  private

  def run? = record.is_a?(PayrollRun)

  class Scope < ApplicationPolicy::Scope
    def resolve = user.permission?("payroll.read") ? scope.all : scope.none
  end
end
