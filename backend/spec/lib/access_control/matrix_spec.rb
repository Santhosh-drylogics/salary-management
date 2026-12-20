require "rails_helper"

RSpec.describe "Role-permission mappings" do
  def permissions_for(role_key) = Role.find_by!(key: role_key).permissions.pluck(:key).sort

  it "seeds every permission in the matrix" do
    expect(Permission.pluck(:key)).to match_array(AccessControl::Matrix::ALL)
  end

  it "includes the granular permissions from the specification" do
    expect(AccessControl::Matrix::ALL).to include(
      *%w[employees.read employees.create employees.update employees.delete
          salaries.read salaries.create salaries.update salaries.approve
          departments.manage designations.manage salary_structures.manage
          audit_logs.read users.manage roles.manage]
    )
  end

  it "seeds the seven initial roles" do
    expect(Role.pluck(:name)).to match_array(
      [ "Super Admin", "HR Admin", "HR Manager", "HR Executive", "Finance Manager", "Department Head", "Auditor" ]
    )
  end

  AccessControl::Matrix::ROLE_PERMISSIONS.each do |role_key, expected|
    it "maps #{role_key} to exactly its matrix permissions" do
      expect(permissions_for(role_key)).to eq(expected.sort)
    end
  end

  it "only references known permissions" do
    AccessControl::Matrix::ROLE_PERMISSIONS.each_value do |keys|
      expect(AccessControl::Matrix::ALL).to include(*keys)
    end
  end

  it "grants Super Admin every permission" do
    expect(permissions_for("super_admin")).to eq(AccessControl::Matrix::ALL.sort)
  end

  it "gives Department Head and Auditor no write permissions" do
    writes = %w[create update delete approve manage inputs prepare]
    %w[department_head auditor].each do |role|
      expect(permissions_for(role).grep(/\.(#{writes.join('|')})\z/)).to be_empty, role
    end
  end

  it "lets Finance Manager approve payroll, organization-wide, and nothing else" do
    writes = permissions_for("finance_manager").grep(/\.(create|update|delete|approve|manage|inputs|prepare)\z/)
    expect(writes).to eq([ "payroll.approve" ])
    expect(permissions_for("finance_manager")).to include(AccessControl::Matrix::ORG_WIDE)
  end

  it "separates payroll preparation (HR Admin) from approval (Finance)" do
    expect(permissions_for("hr_admin")).to include("payroll.prepare").and(exclude("payroll.approve"))
    expect(permissions_for("finance_manager")).to include("payroll.approve").and(exclude("payroll.prepare"))
  end

  it "includes the v2 payroll permissions" do
    expect(AccessControl::Matrix::ALL).to include(
      *%w[salary_components.manage statutory_settings.manage tax_declarations.read tax_declarations.manage
          payroll.read payroll.inputs payroll.prepare payroll.approve employees.pii.read]
    )
  end

  it "is idempotent" do
    expect { AccessControl::Seeder.call }.not_to change { [ Permission.count, Role.count, RolePermission.count ] }
  end

  it "unions permissions across multiple roles" do
    user = create(:user, role_keys: %w[department_head hr_executive])
    expect(user.permission?("employees.update")).to be true
    expect(user.permission?("salaries.read")).to be true
    expect(user.permission?("salaries.update")).to be false
  end

  it "grants nothing to a user with no roles or an inactive user" do
    expect(create(:user).permission_keys).to be_empty
    inactive = create(:user, :super_admin, active: false)
    expect(inactive.permission?("employees.read")).to be false
  end
end
