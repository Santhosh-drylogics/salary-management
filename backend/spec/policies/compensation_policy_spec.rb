require "rails_helper"

RSpec.describe CompensationPolicy do
  subject(:policy) { described_class.new(user, compensation) }

  let(:eng) { build_stubbed(:department) }
  let(:fin) { build_stubbed(:department) }
  let(:eng_in) { stub_employee(department: eng, country_code: "IN") }
  let(:proposer) { build_stubbed(:user) }
  let(:compensation) { build_stubbed(:compensation, employee: eng_in, salary_structure: nil, created_by: proposer) }

  context "HR Manager in scope" do
    let(:user) { stub_user(:hr_manager, departments: [ eng ]) }

    it { is_expected.to permit_actions(%i[index new show breakdown create update destroy approve]) }
  end

  context "HR Manager scoped by country" do
    let(:user) { stub_user(:hr_manager, countries: %w[IN]) }

    it { is_expected.to permit_actions(%i[show approve]) }
  end

  context "HR Manager out of scope" do
    let(:user) { stub_user(:hr_manager, departments: [ fin ]) }

    it { is_expected.to permit_actions(%i[index new]) }
    it { is_expected.to forbid_actions(%i[show breakdown create update destroy approve]) }
  end

  context "HR Manager with no access scope at all" do
    let(:user) { stub_user(:hr_manager) }

    it { is_expected.to forbid_actions(%i[show create update approve]) }
  end

  context "HR Manager approving their own proposal" do
    let(:user) { stub_user(:hr_manager, departments: [ eng ]) }
    let(:proposer) { user }

    it { is_expected.to forbid_action(:approve) }
    it { is_expected.to permit_actions(%i[update destroy]) }
  end

  context "already approved compensation" do
    let(:user) { stub_user(:super_admin) }
    let(:compensation) { build_stubbed(:compensation, :approved, employee: eng_in, salary_structure: nil, created_by: proposer) }

    it { is_expected.to forbid_actions(%i[update destroy approve]) }
    it { is_expected.to permit_actions(%i[show breakdown]) }
  end

  context "with the Compensation class instead of a record (collection checks)" do
    let(:user) { stub_user(:super_admin) }
    let(:compensation) { Compensation }

    it { is_expected.to permit_actions(%i[index new]) }
    it { is_expected.to forbid_actions(%i[show create]) }
  end

  %i[hr_executive finance_manager department_head auditor].each do |role|
    context "#{role} (read-only for compensation)" do
      let(:user) { stub_user(role, departments: [ eng ]) }

      it { is_expected.to permit_actions(%i[index show breakdown]) }
      it { is_expected.to forbid_actions(%i[new create update destroy approve]) }
    end
  end

  context "inactive user" do
    let(:user) { stub_user(:super_admin, active: false) }

    it { is_expected.to forbid_all_actions }
  end

  context "user without roles" do
    let(:user) { stub_user(departments: [ eng ]) }

    it { is_expected.to forbid_all_actions }
  end

  describe "Scope" do
    def resolve(user) = described_class::Scope.new(user, Compensation).resolve

    it "is empty without salaries.read" do
      expect(resolve(stub_user(permissions: %w[employees.read organization.access_all]))).to eq(Compensation.none)
    end

    it "returns everything for organization-wide readers" do
      expect(resolve(stub_user(:auditor))).to be(Compensation)
    end

    it "limits scoped readers to compensations of employees in their scope" do
      user = stub_user(:hr_manager, departments: [ eng ])
      resolver = user.access_scope_resolver
      expect(resolver).to receive(:employee_records).with(Compensation).and_call_original

      sql = resolve(user).to_sql
      expect(sql).to include('"compensations"."employee_id" IN (SELECT "employees"."id" FROM "employees"')
      expect(sql).to include(%("employees"."department_id" = #{eng.id}))
    end
  end
end
