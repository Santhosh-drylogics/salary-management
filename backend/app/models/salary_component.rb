# Master list of pay components. Earnings are placed in structures; the
# statutory ones (PF, ESI, PT, TDS, gratuity) are computed by the engine.
class SalaryComponent < ApplicationRecord
  STATUTORY_CODES = %w[pf_employee pf_employer esi_employee esi_employer pt tds gratuity].freeze

  has_many :structure_components, dependent: :restrict_with_error

  enum :kind, { earning: "earning", deduction: "deduction", employer_contribution: "employer_contribution" }, validate: true

  normalizes :code, with: ->(c) { c.strip.upcase }

  validates :code, presence: true, uniqueness: true, format: { with: /\A[A-Z][A-Z0-9_]{1,19}\z/ }
  validates :name, presence: true
  validates :statutory_code, inclusion: { in: STATUTORY_CODES }, uniqueness: true, allow_nil: true

  scope :ordered, -> { order(:display_order, :id) }

  def statutory? = statutory_code.present?

  def as_engine_data
    { code:, name:, kind:, taxable:, prorate_on_lop:, pf_wage:, esi_wage:, statutory_code:, display_order: }
  end
end
