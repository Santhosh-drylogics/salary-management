require "rails_helper"

RSpec.describe PayrollEntryPolicy do
  let(:eng) { build_stubbed(:department) }
  let(:fin) { build_stubbed(:department) }
  let(:employee) { stub_employee(department: eng) }

  def entry(run_status) = PayrollEntry.new(id: 1, employee:, payroll_run: PayrollRun.new(id: 2, status: run_status))

  it "lists entries for payroll.read holders" do
    expect(described_class.new(stub_user(:department_head), PayrollEntry)).to permit_action(:index)
    expect(described_class.new(stub_user(permissions: %w[salaries.read]), PayrollEntry)).to forbid_action(:index)
  end

  it "shows an entry only when its employee is in scope" do
    expect(described_class.new(stub_user(:department_head, departments: [ eng ]), entry("computed"))).to permit_action(:show)
    expect(described_class.new(stub_user(:department_head, departments: [ fin ]), entry("computed"))).to forbid_action(:show)
    expect(described_class.new(stub_user(permissions: %w[organization.access_all]), entry("computed")))
      .to forbid_action(:show)
  end

  it "refuses show for something that is not an entry" do
    expect(described_class.new(stub_user(:auditor), PayrollEntry)).to forbid_actions(%i[show payslip])
  end

  it "offers payslips only for approved runs" do
    user = stub_user(:auditor)
    expect(described_class.new(user, entry("approved"))).to permit_action(:payslip)
    expect(described_class.new(user, entry("computed"))).to forbid_action(:payslip)
    expect(described_class.new(stub_user(:hr_executive, departments: [ fin ]), entry("approved"))).to forbid_action(:payslip)
  end

  describe "Scope" do
    it "is empty without payroll.read" do
      expect(described_class::Scope.new(stub_user(permissions: %w[organization.access_all]), PayrollEntry).resolve)
        .to eq(PayrollEntry.none)
    end

    it "returns every entry to organization-wide readers" do
      expect(described_class::Scope.new(stub_user(:finance_manager), PayrollEntry).resolve).to be(PayrollEntry)
    end

    it "restricts scoped readers to entries of employees in scope" do
      sql = described_class::Scope.new(stub_user(:department_head, departments: [ eng ]), PayrollEntry).resolve.to_sql
      expect(sql).to include('"payroll_entries"."employee_id" IN (SELECT "employees"."id"')
        .and include(%("employees"."department_id" = #{eng.id}))
    end
  end
end
