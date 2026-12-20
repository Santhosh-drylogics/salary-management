class PayrollInput < ApplicationRecord
  belongs_to :payroll_run
  belongs_to :employee
  belongs_to :updated_by, class_name: "User", optional: true

  validates :lop_days, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 31 }
  validates :employee_id, uniqueness: { scope: :payroll_run_id }
  validate :items_are_valid

  def engine_items
    items.map do |i|
      { label: i["label"].to_s, kind: i["kind"], amount: BigDecimal(i["amount"].to_s), taxable: i.fetch("taxable", true) }
    end
  end

  private

  def items_are_valid
    errors.add(:items, "must be a list") unless items.is_a?(Array)
    Array(items).each_with_index do |item, n|
      ok = item.is_a?(Hash) && item["label"].present? && %w[earning deduction].include?(item["kind"]) &&
           item["amount"].to_s.match?(/\A\d+(\.\d{1,2})?\z/)
      errors.add(:items, "row #{n + 1} needs a label, kind (earning/deduction) and non-negative amount") unless ok
    end
  end
end
