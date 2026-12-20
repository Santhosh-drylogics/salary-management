# An organizational access scope: limits which employees (and therefore
# salaries) a user can reach. Independent of roles and designations.
class AccessScope < ApplicationRecord
  belongs_to :user
  belongs_to :department, optional: true

  enum :scope_type, { department: "department", country: "country" }, validate: true

  normalizes :country_code, with: ->(code) { code.strip.upcase }

  validates :department, presence: true, if: :department?
  validates :country_code, presence: true, format: { with: /\A[A-Z]{2}\z/ }, if: :country?
  validates :department_id, uniqueness: { scope: :user_id }, if: :department?
  validates :country_code, uniqueness: { scope: :user_id }, if: :country?
  validate :target_matches_type

  private

  def target_matches_type
    errors.add(:country_code, "must be blank for department scope") if department? && country_code.present?
    errors.add(:department, "must be blank for country scope") if country? && department_id.present?
  end
end
