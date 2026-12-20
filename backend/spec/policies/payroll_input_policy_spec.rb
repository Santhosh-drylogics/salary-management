require "rails_helper"

RSpec.describe PayrollInputPolicy do
  let(:eng) { build_stubbed(:department) }
  let(:fin) { build_stubbed(:department) }
  let(:employee) { stub_employee(department: eng) }

  def input(run_status = "draft") = PayrollInput.new(id: 1, employee:, payroll_run: PayrollRun.new(id: 2, status: run_status))

  it "lets payroll.inputs holders edit inputs of in-scope employees on an open run" do
    user = stub_user(:hr_executive, departments: [ eng ])
    %w[draft computed failed].each { |s| expect(described_class.new(user, input(s))).to permit_action(:update) }
  end

  it "refuses inputs on approved or computing runs" do
    user = stub_user(:hr_manager, departments: [ eng ])
    %w[approved computing].each { |s| expect(described_class.new(user, input(s))).to forbid_action(:update) }
  end

  it "refuses out-of-scope employees" do
    expect(described_class.new(stub_user(:hr_executive, departments: [ fin ]), input)).to forbid_action(:update)
  end

  it "refuses users without payroll.inputs" do
    expect(described_class.new(stub_user(:auditor), input)).to forbid_action(:update)
  end

  it "refuses something that is not an input" do
    expect(described_class.new(stub_user(:super_admin), PayrollInput)).to forbid_action(:update)
  end

  it "never allows anything else" do
    expect(described_class.new(stub_user(:super_admin), input)).to forbid_actions(%i[index show create destroy])
  end

  describe "Scope" do
    def resolve(user) = described_class::Scope.new(user, PayrollInput).resolve

    it "is empty without payroll.read or payroll.inputs" do
      expect(resolve(stub_user(permissions: %w[employees.read organization.access_all]))).to eq(PayrollInput.none)
    end

    it "accepts either permission" do
      expect(resolve(stub_user(permissions: %w[payroll.read organization.access_all]))).to be(PayrollInput)
      expect(resolve(stub_user(permissions: %w[payroll.inputs organization.access_all]))).to be(PayrollInput)
    end

    it "restricts scoped users to inputs of employees in scope" do
      expect(resolve(stub_user(:hr_executive, countries: %w[IN])).to_sql)
        .to include('"payroll_inputs"."employee_id" IN (SELECT "employees"."id"')
        .and include(%("employees"."country_code" = 'IN'))
    end
  end
end
