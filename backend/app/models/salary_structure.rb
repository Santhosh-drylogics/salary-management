# A versioned template that splits annual CTC into components. Editing a
# structure that compensations already use creates a new version, so past
# breakdowns and payroll entries stay explainable.
class SalaryStructure < ApplicationRecord
  has_many :structure_components, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :salary_structure
  has_many :salary_components, through: :structure_components
  has_many :compensations, dependent: :restrict_with_error

  accepts_nested_attributes_for :structure_components

  normalizes :country_code, with: ->(code) { code.strip.upcase }

  validates :name, presence: true
  validates :country_code, presence: true, format: { with: /\A[A-Z]{2}\z/ }
  validates :version, numericality: { only_integer: true, greater_than: 0 }
  validate :rules_are_consistent

  after_create { update_column(:lineage_id, id) if lineage_id.nil? }

  scope :active, -> { where(active: true) }

  def in_use? = compensations.exists?

  # Plain data for the pure calculation engine.
  def as_engine_data
    {
      id:, version:, name:, ctc_includes_employer_contributions:,
      components: structure_components.map do |sc|
        { component: sc.salary_component.as_engine_data, calc_type: sc.calc_type, value: sc.value,
          base_code: sc.base_component&.code }
      end
    }
  end

  private

  def rules_are_consistent
    rules = structure_components.reject(&:marked_for_destruction?)
    errors.add(:base, "needs at least one component") if rules.empty?
    balancing = rules.select { |r| r.calc_type == "balancing" }
    errors.add(:base, "needs exactly one balancing component (e.g. Special Allowance)") unless balancing.size == 1
    rules.each_with_index do |rule, i|
      component = rule.salary_component
      next if component.nil?

      errors.add(:base, "#{component.code}: only earnings can be placed in a structure") unless component.earning?
      next unless rule.calc_type == "percent_of_component"

      base = rule.base_component
      earlier = rules[0...i].map(&:salary_component_id)
      if base.nil?
        errors.add(:base, "#{component.code}: choose the component the percentage is based on")
      elsif !earlier.include?(base.id)
        errors.add(:base, "#{component.code}: base #{base.code} must appear earlier in the structure (no cycles)")
      end
    end
    rules.each do |rule|
      if %w[percent_of_ctc percent_of_component].include?(rule.calc_type) && rule.value.to_d > 100
        errors.add(:base, "#{rule.salary_component&.code}: percentage can't exceed 100")
      end
    end
    codes = rules.map(&:salary_component_id)
    errors.add(:base, "a component appears more than once") if codes.uniq.size != codes.size
  end
end
