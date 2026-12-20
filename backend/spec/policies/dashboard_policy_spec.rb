require "rails_helper"

RSpec.describe DashboardPolicy do
  it "shows the dashboard to employees.read holders" do
    expect(described_class.new(stub_user(:department_head), :dashboard)).to permit_action(:show)
    expect(described_class.new(stub_user(permissions: %w[audit_logs.read]), :dashboard)).to forbid_action(:show)
  end

  it "shows payroll figures only to salaries.read holders" do
    expect(described_class.new(stub_user(:hr_executive), :dashboard)).to permit_action(:payroll)
    expect(described_class.new(stub_user(permissions: %w[employees.read]), :dashboard)).to forbid_action(:payroll)
  end

  it "denies everything to inactive users" do
    expect(described_class.new(stub_user(:super_admin, active: false), :dashboard)).to forbid_actions(%i[show payroll])
  end
end
