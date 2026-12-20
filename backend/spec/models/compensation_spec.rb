require "rails_helper"

RSpec.describe Compensation do
  subject { build(:compensation) }

  it { is_expected.to belong_to(:employee) }

  it "has an optional salary structure outside India payroll" do
    us = create(:employee, country_code: "US")
    expect(build(:compensation, employee: us, salary_structure: nil)).to belong_to(:salary_structure).optional
  end

  it { is_expected.to belong_to(:created_by).class_name("User") }
  it { is_expected.to belong_to(:approved_by).class_name("User").optional }
  it { is_expected.to validate_presence_of(:effective_from) }
  it { is_expected.to validate_numericality_of(:annual_ctc).is_greater_than(0) }

  it "accepts only pending and approved statuses" do
    expect(build(:compensation, status: "rejected")).not_to be_valid
    expect(build(:compensation, :approved)).to be_valid
  end

  it "normalizes the currency to a three-letter code" do
    comp = build(:compensation, currency: " inr ")
    expect(comp.currency).to eq("INR")
    expect(build(:compensation, currency: "RUPEE")).not_to be_valid
  end

  it "requires a salary structure for India payroll (IN employee paid in INR)" do
    comp = build(:compensation, salary_structure: nil)
    expect(comp).not_to be_valid
    expect(comp.errors[:salary_structure]).to include("is required for India payroll")
    expect(build(:compensation, salary_structure: nil, currency: "USD")).to be_valid
  end

  it "doesn't require a structure outside India" do
    us = create(:employee, country_code: "US")
    expect(build(:compensation, employee: us, salary_structure: nil)).to be_valid
  end

  it "requires the structure's country to match the employee's" do
    us = create(:employee, country_code: "US")
    comp = build(:compensation, employee: us, salary_structure: PayrollFixtures.standard_structure!)
    expect(comp).not_to be_valid
    expect(comp.errors[:salary_structure]).to include("is for IN, employee is in US")
  end

  it "skips the structure checks without an employee" do
    comp = build(:compensation, employee: nil, currency: "INR", salary_structure: PayrollFixtures.standard_structure!)
    expect(comp).not_to be_valid
    expect(comp.errors[:employee]).to eq([ "must exist" ])
    expect(comp.errors[:salary_structure]).to be_empty
  end

  it "is backed by a database check that the CTC is positive" do
    expect { build(:compensation, annual_ctc: 0).save!(validate: false) }
      .to raise_error(ActiveRecord::StatementInvalid, /compensations_ctc_positive/)
  end

  it "computes the monthly CTC to the paisa" do
    expect(build(:compensation, annual_ctc: 1_000_000).monthly_ctc).to eq(BigDecimal("83333.33"))
  end
end
