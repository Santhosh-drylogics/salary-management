# An employee's tax regime choice and investment declarations for one FY,
# entered by HR on the employee's behalf.
class TaxDeclaration < ApplicationRecord
  belongs_to :employee
  belongs_to :entered_by, class_name: "User", optional: true

  enum :regime, { new: "new", old: "old" }, prefix: :regime, validate: true

  validates :financial_year, presence: true, format: { with: /\A\d{4}-\d{2}\z/ }, uniqueness: { scope: :employee_id }
  validates :monthly_rent, numericality: { greater_than_or_equal_to: 0 }
  validate :items_are_amounts

  def item_amounts = items.to_h.transform_values { |v| BigDecimal(v.to_s) }

  def as_engine_data
    { regime:, items: item_amounts, monthly_rent: monthly_rent.to_d, metro_city: }
  end

  private

  def items_are_amounts
    items.to_h.each do |code, amount|
      errors.add(:items, "#{code} must be a non-negative amount") unless amount.to_s.match?(/\A\d+(\.\d{1,2})?\z/)
    end
  end
end
