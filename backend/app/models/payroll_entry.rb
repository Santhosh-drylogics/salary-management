# One employee's computed pay for a run. Read-only once the run is approved
# (enforced by a database trigger as well as here).
class PayrollEntry < ApplicationRecord
  belongs_to :payroll_run
  belongs_to :employee
  has_many :payroll_line_items, -> { order(:display_order, :id) }, dependent: :delete_all

  enum :status, { ok: "ok", error: "error" }, validate: true

  def readonly? = (persisted? && payroll_run&.approved?) || super

  def lines_by_kind = payroll_line_items.group_by(&:kind)
end
