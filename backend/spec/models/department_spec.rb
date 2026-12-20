require "rails_helper"

RSpec.describe Department do
  subject { build(:department) }

  it { is_expected.to have_many(:designations).dependent(:restrict_with_error) }
  it { is_expected.to have_many(:employees).dependent(:restrict_with_error) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_presence_of(:code) }

  it "normalizes the code and keeps it unique" do
    create(:department, code: "ENG")
    dept = build(:department, code: " eng ")
    expect(dept.code).to eq("ENG")
    expect(dept).not_to be_valid
    expect(dept.errors[:code]).to include("has already been taken")
  end

  it "can't be deleted while employees belong to it" do
    employee = create(:employee)
    expect(employee.department.destroy).to be false
    expect(employee.department.errors[:base].join).to match(/dependent/)
  end
end
