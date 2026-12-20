# Statutory parameters for one country and financial year (PF, ESI, PT,
# income-tax slabs…). Data, not code: a budget or state change means a new
# version, not a deploy. Exactly one version per FY can be active.
class StatutoryRuleSet < ApplicationRecord
  SCHEMA_PATH = Rails.root.join("config/statutory/india_rule_set.schema.json")

  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :activated_by, class_name: "User", optional: true
  has_many :payroll_runs, dependent: :restrict_with_error

  enum :status, { draft: "draft", active: "active", retired: "retired" }, validate: true

  validates :country_code, presence: true, inclusion: { in: %w[IN], message: "only India is supported" }
  validates :financial_year, presence: true, format: { with: /\A\d{4}-\d{2}\z/ }
  validates :version, numericality: { only_integer: true, greater_than: 0 }
  validate :params_match_schema
  validate :active_and_retired_are_immutable, on: :update

  scope :for_period, ->(date) { where(country_code: "IN", financial_year: India.financial_year(date)) }

  def self.schema = @schema ||= JSONSchemer.schema(SCHEMA_PATH)

  def self.active_for(date) = for_period(date).active.first

  def unverified? = params["unverified"] == true

  private

  def params_match_schema
    self.class.schema.validate(params.as_json).first(10).each do |error|
      pointer = error["data_pointer"].presence || "/"
      errors.add(:params, "#{pointer}: #{error['error']}")
    end
  end

  def active_and_retired_are_immutable
    return if status_was == "draft"
    return if changed == %w[status] || (changed - %w[status updated_at]).empty?

    errors.add(:base, "only draft rule sets can be edited; create a new version instead")
  end
end
