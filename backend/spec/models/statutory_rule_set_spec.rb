require "rails_helper"

RSpec.describe StatutoryRuleSet do
  subject { build(:statutory_rule_set) }

  it { is_expected.to belong_to(:created_by).class_name("User").optional }
  it { is_expected.to belong_to(:activated_by).class_name("User").optional }
  it { is_expected.to have_many(:payroll_runs).dependent(:restrict_with_error) }
  it { is_expected.to validate_numericality_of(:version).only_integer.is_greater_than(0) }

  it "supports India only" do
    rs = build(:statutory_rule_set, country_code: "US")
    expect(rs).not_to be_valid
    expect(rs.errors[:country_code]).to include("only India is supported")
  end

  it "requires a YYYY-YY financial year" do
    expect(build(:statutory_rule_set, financial_year: "2026/27")).not_to be_valid
    expect(build(:statutory_rule_set, financial_year: nil)).not_to be_valid
  end

  it "accepts only draft, active and retired" do
    expect(build(:statutory_rule_set, status: "archived")).not_to be_valid
  end

  describe "params schema" do
    it "accepts the seeded FY 2026-27 rules" do
      expect(build(:statutory_rule_set)).to be_valid
    end

    it "reports schema errors with their JSON pointer" do
      params = PayrollFixtures.rules_params.deep_merge("pf" => { "employee_rate" => 120 })
      rs = build(:statutory_rule_set, params:)
      expect(rs).not_to be_valid
      expect(rs.errors[:params]).to include(a_string_starting_with("/pf/employee_rate: "))
    end

    it "points at the root for errors on the whole document" do
      rs = build(:statutory_rule_set, params: {})
      expect(rs).not_to be_valid
      expect(rs.errors[:params]).to include(a_string_starting_with("/: "))
    end

    it "reports at most ten errors" do
      params = PayrollFixtures.rules_params
      bad = params.merge("pf" => params["pf"].transform_values { "x" }, "esi" => params["esi"].transform_values { "x" },
                         "gratuity" => { "rate" => "x" }, "extra1" => 1, "extra2" => 2, "extra3" => 3) # 12 schema errors
      expect(described_class.schema.validate(bad).count).to be > 10
      rs = build(:statutory_rule_set, params: bad)
      rs.valid?
      expect(rs.errors[:params].size).to eq(10)
    end

    it "loads the schema once" do
      expect(described_class.schema).to be(described_class.schema)
    end
  end

  describe "immutability" do
    it "lets a draft be edited" do
      rs = create(:statutory_rule_set)
      expect(rs.update(notes: "tweaked", params: rs.params.merge("unverified" => false))).to be true
    end

    it "lets an active or retired version change status only" do
      rs = create(:statutory_rule_set, status: "active")
      expect(rs.update(notes: "changed")).to be false
      expect(rs.errors[:base]).to include("only draft rule sets can be edited; create a new version instead")
      rs.reload
      expect(rs.update(status: "retired")).to be true
      expect(rs.update(status: "active", updated_at: 1.minute.from_now)).to be true
      expect(rs.update(params: rs.params.merge("unverified" => false))).to be false
    end
  end

  it "allows one active version per financial year (database index)" do
    create(:statutory_rule_set, status: "active")
    expect { create(:statutory_rule_set, status: "active") }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  describe ".active_for / .for_period" do
    it "finds the active India rule set for the financial year of a date" do
      draft = create(:statutory_rule_set)
      active = create(:statutory_rule_set, status: "active")
      create(:statutory_rule_set, financial_year: "2027-28", status: "active")
      expect(described_class.for_period(Date.new(2027, 3, 31))).to contain_exactly(draft, active)
      expect(described_class.active_for(Date.new(2026, 4, 1))).to eq(active)
      expect(described_class.active_for(Date.new(2026, 3, 31))).to be_nil
    end
  end

  it "knows when its values are unverified" do
    expect(build(:statutory_rule_set)).to be_unverified
    expect(build(:statutory_rule_set, params: PayrollFixtures.rules_params.merge("unverified" => false))).not_to be_unverified
  end
end
