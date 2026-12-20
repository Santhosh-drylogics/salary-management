require "rails_helper"

RSpec.describe SalaryComponent do
  subject { described_class.new(code: "BONUS", name: "Bonus", kind: "earning") }

  it { is_expected.to have_many(:structure_components).dependent(:restrict_with_error) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_uniqueness_of(:code).ignoring_case_sensitivity }

  it "normalizes the code and requires an upper-case identifier" do
    expect(described_class.new(code: " bonus_1 ").code).to eq("BONUS_1")
    expect(described_class.new(code: "1BONUS", name: "x", kind: "earning")).not_to be_valid
    expect(described_class.new(code: "B", name: "x", kind: "earning")).not_to be_valid
  end

  it "accepts only known kinds" do
    expect(described_class.new(code: "X1", name: "x", kind: "perk")).not_to be_valid
  end

  it "accepts only known statutory codes, each once" do
    expect(described_class.new(code: "X1", name: "x", kind: "deduction", statutory_code: "lwf")).not_to be_valid
    PayrollFixtures.component("PF_EE")
    dup = described_class.new(code: "X1", name: "x", kind: "deduction", statutory_code: "pf_employee")
    expect(dup).not_to be_valid
    expect(dup.errors[:statutory_code]).to include("has already been taken")
  end

  it "knows whether it is statutory" do
    expect(PayrollFixtures.component("TDS")).to be_statutory
    expect(PayrollFixtures.component("BASIC")).not_to be_statutory
  end

  it "orders by display order, then id" do
    PayrollFixtures.all_components!
    expect(described_class.ordered.first(2).map(&:display_order)).to eq([ 10, 10 ])
    expect(described_class.ordered.last.code).to eq("GRATUITY")
  end

  it "exposes plain data for the engine" do
    expect(PayrollFixtures.component("BASIC").as_engine_data).to eq(
      code: "BASIC", name: "Basic", kind: "earning", taxable: true, prorate_on_lop: true, pf_wage: true,
      esi_wage: true, statutory_code: nil, display_order: 10
    )
  end

  it "can't be deleted while a structure uses it" do
    PayrollFixtures.standard_structure!
    basic = described_class.find_by!(code: "BASIC")
    expect(basic.destroy).to be false
  end
end
