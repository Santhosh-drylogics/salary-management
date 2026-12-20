require "rails_helper"

RSpec.describe EmployeePolicy do
  subject(:policy) { described_class.new(user, employee) }

  let(:eng) { build_stubbed(:department) }
  let(:fin) { build_stubbed(:department) }
  let(:employee) { stub_employee(department: eng, country_code: "IN") }

  context "Super Admin" do
    let(:user) { stub_user(:super_admin) }

    it { is_expected.to permit_actions(%i[index export new show create update destroy preview_breakdown]) }
    it { expect(policy.read_pii?).to be true }
  end

  context "HR Executive in scope" do
    let(:user) { stub_user(:hr_executive, departments: [ eng ]) }

    it { is_expected.to permit_actions(%i[index export new show create update]) }
    it { is_expected.to forbid_actions(%i[destroy preview_breakdown]) }
    it { expect(policy.read_pii?).to be false }
  end

  context "HR Executive out of scope" do
    let(:user) { stub_user(:hr_executive, departments: [ fin ]) }

    it { is_expected.to permit_actions(%i[index new]) }
    it { is_expected.to forbid_actions(%i[show create update destroy]) }
  end

  context "HR Manager scoped to a department and a country" do
    let(:user) { stub_user(:hr_manager, departments: [ eng ], countries: %w[US]) }

    it "needs the employee to match both" do
      expect(policy).to forbid_actions(%i[show update preview_breakdown])
      expect(described_class.new(user, stub_employee(department: eng, country_code: "US")))
        .to permit_actions(%i[show update preview_breakdown])
    end
  end

  context "with a non-employee record" do
    let(:user) { stub_user(:super_admin) }
    let(:employee) { Employee }

    it { is_expected.to permit_actions(%i[index new]) }
    it { is_expected.to forbid_actions(%i[show create update destroy preview_breakdown]) }
  end

  %i[finance_manager auditor department_head].each do |role|
    context role.to_s do
      let(:user) { stub_user(role, departments: [ eng ]) }

      it { is_expected.to permit_actions(%i[index show export]) }
      it { is_expected.to forbid_actions(%i[new create update destroy]) }
    end
  end

  it "shows full PII only to employees.pii.read holders" do
    expect(described_class.new(stub_user(:finance_manager), employee).read_pii?).to be true
    expect(described_class.new(stub_user(:hr_manager), employee).read_pii?).to be false
  end

  it "permits the base and statutory attributes" do
    expect(described_class.new(stub_user(:super_admin), employee).permitted_attributes)
      .to include(:employee_code, :department_id, :pan, :bank_account_number, :tax_regime)
      .and eq(described_class::BASE_ATTRIBUTES + described_class::STATUTORY_ATTRIBUTES)
  end

  context "no roles" do
    let(:user) { stub_user(departments: [ eng ]) }

    it { is_expected.to forbid_all_actions }
    it { expect(described_class::Scope.new(user, Employee).resolve).to eq(Employee.none) }
  end

  describe "Scope" do
    it "returns every employee to organization-wide readers" do
      expect(described_class::Scope.new(stub_user(:auditor), Employee).resolve).to be(Employee)
    end

    it "filters scoped readers by department and country" do
      sql = described_class::Scope.new(stub_user(:department_head, departments: [ eng ], countries: %w[IN]), Employee)
                              .resolve.to_sql
      expect(sql).to include(%("employees"."department_id" = #{eng.id})).and include(%("employees"."country_code" = 'IN'))
    end

    it "returns nothing to readers without any scope (default deny)" do
      expect(described_class::Scope.new(stub_user(:hr_manager), Employee).resolve).to eq(Employee.none)
    end
  end

  it "requires a signed-in user" do
    expect { described_class.new(nil, employee) }.to raise_error(Pundit::NotAuthorizedError, "must be signed in")
    expect { described_class::Scope.new(nil, Employee) }.to raise_error(Pundit::NotAuthorizedError)
  end
end
