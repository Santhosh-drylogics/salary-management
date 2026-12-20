require "rails_helper"

RSpec.describe Designation do
  it { is_expected.to belong_to(:department) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_numericality_of(:level).only_integer.is_greater_than(0) }

  it "is unique per department" do
    existing = create(:designation, name: "Engineer")
    expect(build(:designation, name: "Engineer", department: existing.department)).not_to be_valid
    expect(build(:designation, name: "Engineer")).to be_valid
  end

  it "requires an employee's designation to belong to the employee's department" do
    employee = build(:employee, designation: create(:designation))
    expect(employee).not_to be_valid
    expect(employee.errors[:designation]).to be_present
  end

  it "is independent of user roles" do
    expect(Employee.reflect_on_association(:roles)).to be_nil
    expect(Designation.reflect_on_association(:roles)).to be_nil
  end
end
