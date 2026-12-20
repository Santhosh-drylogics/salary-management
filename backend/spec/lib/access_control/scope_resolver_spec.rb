require "rails_helper"

RSpec.describe AccessControl::ScopeResolver do
  include_context "org fixture"

  def visible(user) = described_class.new(user).employees.to_a

  it "returns nothing when the user has no scopes and no org-wide permission (default deny)" do
    user = create(:user, :hr_manager)
    expect(visible(user)).to be_empty
    expect(described_class.new(user).covers?(eng_in)).to be false
  end

  it "restricts by department" do
    user = create(:user, :department_head, departments: [ eng ])
    expect(visible(user)).to contain_exactly(eng_in, eng_us)
  end

  it "restricts by country" do
    user = create(:user, :hr_manager, countries: [ "US" ])
    expect(visible(user)).to contain_exactly(eng_us, fin_us)
  end

  it "intersects department and country scopes" do
    user = create(:user, :hr_executive, departments: [ eng ], countries: [ "IN" ])
    expect(visible(user)).to contain_exactly(eng_in)
    expect(described_class.new(user).covers?(eng_us)).to be false
  end

  it "unions multiple scopes of the same type" do
    user = create(:user, :hr_manager, departments: [ eng, fin ], countries: [ "IN" ])
    expect(visible(user)).to contain_exactly(eng_in, fin_in)
  end

  it "gives organization-wide access with organization.access_all" do
    user = create(:user, :auditor)
    expect(visible(user)).to match_array(all_employees)
  end

  it "scopes employee-owned records (compensations) through the employee" do
    in_comp = create(:compensation, employee: eng_in)
    create(:compensation, employee: fin_us)
    user = create(:user, :department_head, departments: [ eng ], countries: [ "IN" ])
    expect(described_class.new(user).employee_records(Compensation.all)).to contain_exactly(in_comp)
  end

  it "returns employee-owned records unfiltered for an organization-wide user" do
    comps = [ create(:compensation, employee: eng_in), create(:compensation, employee: fin_us) ]
    expect(described_class.new(create(:user, :auditor)).employee_records(Compensation.all)).to match_array(comps)
  end

  it "covers any employee for an organization-wide user, but never a missing one" do
    resolver = described_class.new(create(:user, :auditor))
    expect(all_employees.map { |e| resolver.covers?(e) }).to all(be true)
    expect(resolver.covers?(nil)).to be false
  end

  it "covers only employees matching every kind of scope" do
    resolver = described_class.new(create(:user, :hr_manager, countries: [ "US" ]))
    expect(all_employees.select { |e| resolver.covers?(e) }).to contain_exactly(eng_us, fin_us)
  end
end
