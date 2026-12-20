require "rails_helper"

RSpec.describe StructureComponent do
  it { is_expected.to belong_to(:salary_structure) }
  it { is_expected.to belong_to(:salary_component) }
  it { is_expected.to belong_to(:base_component).class_name("SalaryComponent").optional }
  it { is_expected.to validate_inclusion_of(:calc_type).in_array(described_class::CALC_TYPES) }
  it { is_expected.to validate_numericality_of(:value).is_greater_than_or_equal_to(0) }
end
