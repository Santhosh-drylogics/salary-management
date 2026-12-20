# An employee's annual CTC and the salary structure that breaks it down.
# Proposed (pending) by HR, approved by someone else (maker-checker).
class Compensation < ApplicationRecord
  belongs_to :employee
  belongs_to :salary_structure, optional: true
  belongs_to :created_by, class_name: "User"
  belongs_to :approved_by, class_name: "User", optional: true

  enum :status, { pending: "pending", approved: "approved" }, validate: true

  normalizes :currency, with: ->(c) { c.strip.upcase }

  validates :annual_ctc, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true, format: { with: /\A[A-Z]{3}\z/ }
  validates :effective_from, presence: true
  validates :salary_structure, presence: { message: "is required for India payroll" }, if: -> { employee&.country_code == "IN" && currency == "INR" }
  validate :structure_matches_country

  def monthly_ctc = (annual_ctc / 12).round(2)

  private

  def structure_matches_country
    return if salary_structure.nil? || employee.nil?

    errors.add(:salary_structure, "is for #{salary_structure.country_code}, employee is in #{employee.country_code}") if salary_structure.country_code != employee.country_code
  end
end
