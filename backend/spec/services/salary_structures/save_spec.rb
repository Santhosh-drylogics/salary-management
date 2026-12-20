require "rails_helper"

RSpec.describe SalaryStructures::Save do
  let(:actor) { create(:user, :hr_admin) }
  let(:basic) { PayrollFixtures.component("BASIC") }
  let(:hra) { PayrollFixtures.component("HRA") }
  let(:special) { PayrollFixtures.component("SPECIAL") }
  let(:components) do
    [ { "salary_component_id" => basic.id, "calc_type" => "percent_of_ctc", "value" => 50, "base_component_id" => "" },
      { "salary_component_id" => hra.id, "calc_type" => "percent_of_component", "value" => 40, "base_component_id" => basic.id },
      { "salary_component_id" => special.id, "calc_type" => "balancing", "value" => nil } ]
  end
  let(:attributes) { { "name" => "Lean India", "country_code" => "in", "description" => "Two parts", "components" => components } }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  def rows(structure)
    structure.reload.structure_components.map { |c| [ c.salary_component.code, c.calc_type, c.value.to_i, c.base_component&.code, c.position ] }
  end

  it "creates a structure with its components in order and audits it" do
    structure = described_class.call(actor:, attributes:)

    expect(structure).to be_persisted
    expect(structure).to have_attributes(name: "Lean India", country_code: "IN", description: "Two parts", version: 1,
                                         lineage_id: structure.id, active: true)
    expect(rows(structure)).to eq([ [ "BASIC", "percent_of_ctc", 50, nil, 0 ], [ "HRA", "percent_of_component", 40, "BASIC", 1 ],
                                    [ "SPECIAL", "balancing", 0, nil, 2 ] ])
    expect(AuditLogger).to have_received(:log).with(
      action: "salary_structure.create", actor:, resource: structure,
      metadata: { version: 1, lineage_id: structure.id, components: components.map { |c| c.symbolize_keys.slice(:salary_component_id, :calc_type, :value, :base_component_id) } }
    )
  end

  it "edits an unused structure in place, replacing its components" do
    structure = described_class.call(actor:, attributes:)
    updated = described_class.call(actor:, structure:, attributes: { name: "Renamed", components: [ components.first.merge("calc_type" => "fixed", "value" => 1000), components.last ] })

    expect(updated).to eq(structure)
    expect(updated.reload).to have_attributes(name: "Renamed", version: 1)
    expect(rows(updated)).to eq([ [ "BASIC", "fixed", 1000, nil, 0 ], [ "SPECIAL", "balancing", 0, nil, 1 ] ])
    expect(AuditLogger).to have_received(:log).with(hash_including(action: "salary_structure.update", resource: structure))
  end

  it "creates version N+1 of a structure compensations use, and deactivates the old one" do
    structure = described_class.call(actor:, attributes: attributes.merge("ctc_includes_employer_contributions" => false))
    create(:compensation, employee: create(:employee, country_code: "IN"), salary_structure: structure)
    SalaryStructure.create!(name: "Old copy", country_code: "IN", version: 4, lineage_id: structure.id, active: false,
                            structure_components: [ StructureComponent.new(salary_component: special, calc_type: "balancing", value: 0) ])

    revised = described_class.call(actor:, structure:, attributes: { description: "Revised", components: })

    expect(revised).not_to eq(structure)
    expect(revised).to have_attributes(name: "Lean India", country_code: "IN", description: "Revised", version: 5,
                                       lineage_id: structure.id, active: true, ctc_includes_employer_contributions: false)
    expect(structure.reload).to have_attributes(active: false, description: "Two parts")
    expect(rows(structure).size).to eq(3)
    expect(rows(revised).size).to eq(3)
    expect(AuditLogger).to have_received(:log).with(hash_including(action: "salary_structure.new_version", resource: revised,
                                                                   metadata: hash_including(version: 5, lineage_id: structure.id)))
  end

  it "rejects a structure without components and saves nothing" do
    expect { described_class.call(actor:, attributes: attributes.except("components")) }
      .to raise_error(ActiveRecord::RecordInvalid, /at least one component/).and not_change(SalaryStructure, :count)
  end

  it "rolls back the new version when it is invalid" do
    structure = described_class.call(actor:, attributes:)
    create(:compensation, employee: create(:employee, country_code: "IN"), salary_structure: structure)
    expect { described_class.call(actor:, structure:, attributes: { components: [ components.first ] }) }
      .to raise_error(ActiveRecord::RecordInvalid, /balancing/).and not_change(SalaryStructure, :count)
    expect(structure.reload).to be_active
  end

  it "denies creating without salary_structures.manage" do
    expect { described_class.call(actor: create(:user, :hr_manager), attributes:) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(SalaryStructure, :count)
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "salary_structure.save", resource: nil,
                                                                      metadata: { query: "create?", source: described_class.name }))
  end

  it "denies updating without salary_structures.manage" do
    structure = described_class.call(actor:, attributes:)
    expect { described_class.call(actor: create(:user, :hr_manager), structure:, attributes: { name: "X" }) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(structure.reload.name).to eq("Lean India")
    expect(AuditLogger).to have_received(:denied).with(hash_including(resource: structure, metadata: hash_including(query: "update?")))
  end
end
