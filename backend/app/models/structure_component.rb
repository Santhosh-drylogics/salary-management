class StructureComponent < ApplicationRecord
  CALC_TYPES = %w[percent_of_ctc percent_of_component fixed balancing].freeze

  belongs_to :salary_structure, inverse_of: :structure_components
  belongs_to :salary_component
  belongs_to :base_component, class_name: "SalaryComponent", optional: true

  validates :calc_type, inclusion: { in: CALC_TYPES }
  validates :value, numericality: { greater_than_or_equal_to: 0 }
end
