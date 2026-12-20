# One monthly payroll run for the whole organization (India employees).
class PayrollRun < ApplicationRecord
  belongs_to :statutory_rule_set
  belongs_to :prepared_by, class_name: "User"
  belongs_to :approved_by, class_name: "User", optional: true
  has_many :payroll_inputs, dependent: :destroy
  has_many :payroll_entries, dependent: :destroy

  enum :status, { draft: "draft", computing: "computing", computed: "computed", failed: "failed", approved: "approved" },
    validate: true

  validates :period, presence: true, uniqueness: true
  validate :period_is_first_of_month

  scope :locked, -> { where(status: "approved") }

  def locked? = approved?
  def financial_year = India.financial_year(period)
  def period_end = period.end_of_month
  def label = period.strftime("%B %Y")

  def progress
    { total: total_employees, computed: computed_count, errors: error_count }
  end

  private

  def period_is_first_of_month
    errors.add(:period, "must be the first day of a month") if period && period.day != 1
  end
end
