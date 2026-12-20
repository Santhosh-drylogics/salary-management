require "rails_helper"

RSpec.describe SalaryStructure do
  before { PayrollFixtures.all_components! }

  def comp(code) = PayrollFixtures.component(code)

  def structure(rules, **attrs)
    described_class.new(name: "S", country_code: "IN", **attrs).tap do |s|
      rules.each_with_index do |(code, calc_type, value, base), i|
        s.structure_components.build(salary_component: comp(code), calc_type:, value:, base_component: base && comp(base),
                                     position: i)
      end
    end
  end

  def errors_for(rules) = structure(rules).tap(&:valid?).errors[:base]

  let(:valid_rules) { [ [ "BASIC", "percent_of_ctc", 40 ], [ "HRA", "percent_of_component", 50, "BASIC" ], [ "SPECIAL", "balancing", 0 ] ] }

  it { is_expected.to have_many(:salary_components).through(:structure_components) }
  it { is_expected.to have_many(:compensations).dependent(:restrict_with_error) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_numericality_of(:version).only_integer.is_greater_than(0) }

  it "normalizes and validates the country code" do
    s = structure(valid_rules, country_code: " in ")
    expect(s.country_code).to eq("IN")
    expect(s).to be_valid
    expect(structure(valid_rules, country_code: "IND")).not_to be_valid
  end

  describe "rule consistency" do
    it "needs at least one component and exactly one balancing one" do
      expect(errors_for([])).to include("needs at least one component",
                                        "needs exactly one balancing component (e.g. Special Allowance)")
      expect(errors_for([ [ "BASIC", "balancing", 0 ], [ "SPECIAL", "balancing", 0 ] ]))
        .to include("needs exactly one balancing component (e.g. Special Allowance)")
    end

    it "ignores components marked for destruction" do
      s = structure(valid_rules + [ [ "CONV", "balancing", 0 ] ])
      s.structure_components.last.mark_for_destruction
      expect(s).to be_valid
    end

    it "accepts only earnings" do
      expect(errors_for(valid_rules + [ [ "PF_EE", "fixed", 100 ] ]))
        .to include("PF_EE: only earnings can be placed in a structure")
    end

    it "skips rules without a component (reported by the component itself)" do
      s = structure(valid_rules)
      s.structure_components.build(calc_type: "percent_of_ctc", value: 150, position: 9)
      s.valid?
      expect(s.errors[:base]).to eq([ ": percentage can't exceed 100" ])
      expect(s.errors[:"structure_components.salary_component"]).to include("must exist")
    end

    it "needs a percentage base that appears earlier" do
      expect(errors_for([ [ "HRA", "percent_of_component", 50 ], [ "SPECIAL", "balancing", 0 ] ]))
        .to include("HRA: choose the component the percentage is based on")
      expect(errors_for([ [ "HRA", "percent_of_component", 50, "BASIC" ], [ "BASIC", "percent_of_ctc", 40 ],
                          [ "SPECIAL", "balancing", 0 ] ]))
        .to include("HRA: base BASIC must appear earlier in the structure (no cycles)")
    end

    it "caps percentages at 100" do
      expect(errors_for([ [ "BASIC", "percent_of_ctc", 101 ], [ "SPECIAL", "balancing", 0 ] ]))
        .to include("BASIC: percentage can't exceed 100")
      expect(errors_for([ [ "BASIC", "percent_of_ctc", 40 ], [ "HRA", "percent_of_component", 150, "BASIC" ],
                          [ "SPECIAL", "balancing", 0 ] ]))
        .to include("HRA: percentage can't exceed 100")
      expect(errors_for([ [ "CONV", "fixed", 5000 ], [ "SPECIAL", "balancing", 0 ] ])).to be_empty
    end

    it "rejects a component used twice" do
      expect(errors_for(valid_rules + [ [ "BASIC", "fixed", 100 ] ])).to include("a component appears more than once")
    end
  end

  describe "lineage" do
    it "starts a new lineage at its own id" do
      s = structure(valid_rules).tap(&:save!)
      expect(s.lineage_id).to eq(s.id)
      expect(s.reload.lineage_id).to eq(s.id)
    end

    it "keeps a given lineage for a new version" do
      first = structure(valid_rules).tap(&:save!)
      second = structure(valid_rules, version: 2, lineage_id: first.id).tap(&:save!)
      expect(second.reload.lineage_id).to eq(first.id)
    end
  end

  it "lists active structures" do
    active = structure(valid_rules).tap(&:save!)
    structure(valid_rules, name: "Old", active: false).save!
    expect(described_class.active).to contain_exactly(active)
  end

  it "knows whether compensations use it" do
    s = PayrollFixtures.standard_structure!
    expect(s.in_use?).to be false
    create(:compensation, salary_structure: s)
    expect(s.in_use?).to be true
  end

  it "exposes plain data for the engine, in position order" do
    data = PayrollFixtures.standard_structure!.as_engine_data
    expect(data).to include(version: 1, name: "Standard India", ctc_includes_employer_contributions: true)
    expect(data[:components].map { |c| c[:component][:code] }).to eq(%w[BASIC HRA CONV SPECIAL])
    expect(data[:components][1]).to include(calc_type: "percent_of_component", value: 50, base_code: "BASIC")
    expect(data[:components][0][:base_code]).to be_nil
    expect(Payroll::Breakdown.call(structure: data, annual_ctc: 1_200_000, rules: PayrollFixtures.rules).annual_gross)
      .to be_positive
  end
end
