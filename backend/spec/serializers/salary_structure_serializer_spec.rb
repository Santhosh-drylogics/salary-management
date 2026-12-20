require "rails_helper"

RSpec.describe SalaryStructureSerializer do
  let(:basic) { SalaryComponent.new(id: 1, code: "BASIC", name: "Basic") }
  let(:hra) { SalaryComponent.new(id: 2, code: "HRA", name: "House Rent Allowance") }
  let(:structure) do
    SalaryStructure.new(id: 3, name: "Standard India", country_code: "IN", version: 2, lineage_id: 1, active: true,
                        description: "Default", ctc_includes_employer_contributions: true)
  end
  let(:components) do
    [ StructureComponent.new(id: 10, salary_component: basic, calc_type: "percent_of_ctc", value: BigDecimal("40"), position: 0),
      StructureComponent.new(id: 11, salary_component: hra, calc_type: "percent_of_component", value: BigDecimal("50"),
                             base_component: basic, position: 1) ]
  end

  def stub_usage(in_use)
    allow(structure).to receive_messages(structure_components: components,
                                         compensations: instance_double(ActiveRecord::Relation, exists?: in_use))
  end

  it "serializes the structure and its ordered component rules" do
    stub_usage(true)

    expect(described_class.new(structure).as_json).to eq(
      id: 3, name: "Standard India", country_code: "IN", version: 2, lineage_id: 1, active: true, description: "Default",
      ctc_includes_employer_contributions: true, in_use: true,
      components: [
        { id: 10, salary_component_id: 1, code: "BASIC", name: "Basic", calc_type: "percent_of_ctc", value: "40.0",
          base_component_id: nil, base_code: nil, position: 0 },
        { id: 11, salary_component_id: 2, code: "HRA", name: "House Rent Allowance", calc_type: "percent_of_component",
          value: "50.0", base_component_id: 1, base_code: "BASIC", position: 1 }
      ]
    )
  end

  it "reports a structure no compensation uses" do
    stub_usage(false)
    expect(described_class.new(structure).as_json[:in_use]).to be false
  end
end
