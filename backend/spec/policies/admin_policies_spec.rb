require "rails_helper"

RSpec.describe "Administrative policies" do
  let(:read_only_roles) { %i[hr_manager hr_executive finance_manager department_head auditor] }

  {
    DepartmentPolicy => [ Department, "departments.manage" ],
    DesignationPolicy => [ Designation, "designations.manage" ]
  }.each do |policy_class, (model, perm)|
    describe policy_class do
      it "lets #{perm} holders read and write" do
        expect(policy_class.new(stub_user(:hr_admin), nil)).to permit_actions(%i[index show create update destroy])
      end

      it "lets a holder of only #{perm} read too" do
        expect(policy_class.new(stub_user(permissions: [ perm ]), nil)).to permit_actions(%i[index show create])
      end

      it "lets employees.read holders read but not write" do
        read_only_roles.each do |role|
          policy = policy_class.new(stub_user(role), nil)
          expect(policy).to permit_actions(%i[index show])
          expect(policy).to forbid_actions(%i[create update destroy])
        end
      end

      it "forbids everything without permissions" do
        expect(policy_class.new(stub_user, nil)).to forbid_all_actions
      end

      describe "Scope" do
        it "returns every row to readers" do
          expect(policy_class::Scope.new(stub_user(:auditor), model).resolve).to eq(model.all)
        end

        it "returns nothing otherwise" do
          expect(policy_class::Scope.new(stub_user, model).resolve).to eq(model.none)
        end
      end
    end
  end

  describe SalaryStructurePolicy do
    it "lets salary_structures.manage holders write" do
      expect(described_class.new(stub_user(:hr_admin), nil))
        .to permit_actions(%i[index show create update destroy preview])
      expect(described_class.new(stub_user(permissions: %w[salary_structures.manage]), nil))
        .to permit_actions(%i[index preview create])
    end

    it "denies writes to read-only roles" do
      read_only_roles.each do |role|
        policy = described_class.new(stub_user(role), nil)
        expect(policy).to permit_actions(%i[index show])
        expect(policy).to forbid_actions(%i[create update destroy])
      end
    end

    it "lets compensation proposers preview a structure" do
      expect(described_class.new(stub_user(:hr_manager), nil)).to permit_action(:preview)
      expect(described_class.new(stub_user(:hr_executive), nil)).to forbid_action(:preview)
    end

    it "forbids everything without permissions" do
      expect(described_class.new(stub_user, nil)).to forbid_all_actions
    end

    it "scopes to all structures for readers and none otherwise" do
      expect(described_class::Scope.new(stub_user(:department_head), SalaryStructure).resolve).to eq(SalaryStructure.all)
      expect(described_class::Scope.new(stub_user, SalaryStructure).resolve).to eq(SalaryStructure.none)
    end
  end

  describe AuditLogPolicy do
    it "allows auditors, finance and admins; denies HR roles and department heads" do
      %i[auditor finance_manager hr_admin super_admin].each do |role|
        expect(described_class.new(stub_user(role), AuditLog)).to permit_actions(%i[index show])
      end
      %i[hr_manager hr_executive department_head].each do |role|
        expect(described_class.new(stub_user(role), AuditLog)).to forbid_actions(%i[index show])
      end
    end

    it "never allows writes" do
      expect(described_class.new(stub_user(:super_admin), AuditLog)).to forbid_actions(%i[create update destroy])
    end

    it "scopes to every entry for audit_logs.read holders and none otherwise" do
      expect(described_class::Scope.new(stub_user(:auditor), AuditLog).resolve).to eq(AuditLog.all)
      expect(described_class::Scope.new(stub_user(:hr_manager), AuditLog).resolve).to eq(AuditLog.none)
    end
  end

  describe UserPolicy do
    def role_with(*keys)
      instance_double(Role, permissions: keys.map { |key| Permission.new(key:) })
    end

    let(:super_admin_role) { role_with(*AccessControl::Matrix::ROLE_PERMISSIONS["super_admin"]) }
    let(:hr_manager_role) { role_with(*AccessControl::Matrix::ROLE_PERMISSIONS["hr_manager"]) }

    it "lets users.manage holders manage other users" do
      admin = stub_user(:hr_admin)
      expect(described_class.new(admin, build_stubbed(:user))).to permit_actions(%i[index show create update destroy])
    end

    it "does not let a user delete themselves" do
      admin = stub_user(:super_admin)
      expect(described_class.new(admin, admin)).to forbid_action(:destroy)
    end

    it "prevents HR Admin from assigning roles with permissions they lack" do
      policy = described_class.new(stub_user(:hr_admin), build_stubbed(:user))
      expect(policy.assign_roles?([ super_admin_role ])).to be false
      expect(policy.assign_roles?([ hr_manager_role ])).to be true
      expect(policy.assign_roles?([ hr_manager_role, super_admin_role ])).to be false
    end

    it "lets Super Admin assign any role" do
      expect(described_class.new(stub_user(:super_admin), User).assign_roles?([ super_admin_role ])).to be true
    end

    it "denies non-admins, even for roles they could grant" do
      policy = described_class.new(stub_user(:hr_manager), User)
      expect(policy).to forbid_actions(%i[index show create update destroy])
      expect(policy.assign_roles?([ role_with("employees.read") ])).to be false
    end

    it "scopes to every user for users.manage holders and none otherwise" do
      expect(described_class::Scope.new(stub_user(:hr_admin), User).resolve).to eq(User.all)
      expect(described_class::Scope.new(stub_user(:auditor), User).resolve).to eq(User.none)
    end
  end

  describe RolePolicy do
    it "allows only roles.manage holders to edit roles" do
      expect(described_class.new(stub_user(:super_admin), Role)).to permit_actions(%i[index show update])
      expect(described_class.new(stub_user(:hr_admin), Role)).to forbid_action(:update)
    end

    it "lets users.manage holders see roles so they can assign them" do
      expect(described_class.new(stub_user(:hr_admin), Role)).to permit_actions(%i[index show])
      expect(described_class.new(stub_user(:auditor), Role)).to forbid_actions(%i[index show update])
    end

    it "scopes to every role for viewers and none otherwise" do
      expect(described_class::Scope.new(stub_user(:hr_admin), Role).resolve).to eq(Role.all)
      expect(described_class::Scope.new(stub_user(:finance_manager), Role).resolve).to eq(Role.none)
    end
  end
end
