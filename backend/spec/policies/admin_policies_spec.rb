require "rails_helper"

RSpec.describe "Administrative policies" do
  {
    DepartmentPolicy => "departments.manage",
    DesignationPolicy => "designations.manage",
    SalaryStructurePolicy => "salary_structures.manage"
  }.each do |policy_class, perm|
    describe policy_class do
      it "lets #{perm} holders write" do
        expect(policy_class.new(create(:user, :hr_admin), nil)).to permit_actions(%i[index create update destroy])
      end

      it "denies writes to read-only roles" do
        %i[hr_manager finance_manager auditor department_head].each do |role|
          expect(policy_class.new(create(:user, role), nil)).to forbid_actions(%i[create update destroy])
        end
      end
    end
  end

  describe AuditLogPolicy do
    it "allows auditors, finance and admins; denies HR executives" do
      %i[auditor finance_manager hr_admin super_admin].each do |role|
        expect(AuditLogPolicy.new(create(:user, role), AuditLog)).to permit_action(:index)
      end
      expect(AuditLogPolicy.new(create(:user, :hr_executive), AuditLog)).to forbid_action(:index)
    end
  end

  describe UserPolicy do
    it "prevents HR Admin from assigning roles with permissions they lack" do
      policy = UserPolicy.new(create(:user, :hr_admin), create(:user))
      expect(policy.assign_roles?(Role.where(key: "super_admin"))).to be false
      expect(policy.assign_roles?(Role.where(key: "hr_manager"))).to be true
    end

    it "denies non-admins" do
      expect(UserPolicy.new(create(:user, :hr_manager), User)).to forbid_actions(%i[index create update])
    end
  end

  describe RolePolicy do
    it "allows only roles.manage holders to edit roles" do
      expect(RolePolicy.new(create(:user, :super_admin), Role)).to permit_action(:update)
      expect(RolePolicy.new(create(:user, :hr_admin), Role)).to forbid_action(:update)
    end
  end
end
