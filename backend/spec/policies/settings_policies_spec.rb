require "rails_helper"

RSpec.describe "Settings policies" do
  describe SalaryComponentPolicy do
    it "lets salary readers and structure/component managers read" do
      %w[salaries.read salary_components.manage salary_structures.manage].each do |perm|
        expect(described_class.new(stub_user(permissions: [ perm ]), SalaryComponent)).to permit_actions(%i[index show])
      end
      expect(described_class.new(stub_user(permissions: %w[employees.read]), SalaryComponent)).to forbid_action(:index)
    end

    it "lets only salary_components.manage holders write" do
      expect(described_class.new(stub_user(:hr_admin), SalaryComponent)).to permit_actions(%i[create update destroy])
      expect(described_class.new(stub_user(permissions: %w[salary_structures.manage]), SalaryComponent))
        .to forbid_actions(%i[create update destroy])
    end

    it "scopes to all components for readers and none otherwise" do
      expect(described_class::Scope.new(stub_user(:auditor), SalaryComponent).resolve).to eq(SalaryComponent.all)
      expect(described_class::Scope.new(stub_user, SalaryComponent).resolve).to eq(SalaryComponent.none)
    end
  end

  describe StatutoryRuleSetPolicy do
    def rule_set(status) = StatutoryRuleSet.new(id: 1, status:)

    it "lets anyone working with pay read rule sets" do
      %w[statutory_settings.manage payroll.read tax_declarations.read].each do |perm|
        expect(described_class.new(stub_user(permissions: [ perm ]), StatutoryRuleSet)).to permit_actions(%i[index show])
      end
      expect(described_class.new(stub_user(permissions: %w[salaries.read]), StatutoryRuleSet)).to forbid_action(:index)
    end

    it "lets statutory_settings.manage holders create, edit and activate drafts" do
      admin = stub_user(:hr_admin)
      expect(described_class.new(admin, StatutoryRuleSet)).to permit_action(:create)
      expect(described_class.new(admin, rule_set("draft"))).to permit_actions(%i[update destroy activate])
    end

    it "freezes active and retired rule sets" do
      admin = stub_user(:super_admin)
      %w[active retired].each do |status|
        expect(described_class.new(admin, rule_set(status))).to forbid_actions(%i[update destroy activate])
      end
    end

    it "refuses record checks on something that is not a rule set" do
      expect(described_class.new(stub_user(:super_admin), StatutoryRuleSet)).to forbid_actions(%i[update destroy activate])
    end

    it "denies writes to read-only roles" do
      expect(described_class.new(stub_user(:finance_manager), rule_set("draft")))
        .to forbid_actions(%i[create update destroy activate])
    end

    it "scopes to all rule sets for readers and none otherwise" do
      expect(described_class::Scope.new(stub_user(:hr_executive), StatutoryRuleSet).resolve).to eq(StatutoryRuleSet.all)
      expect(described_class::Scope.new(stub_user, StatutoryRuleSet).resolve).to eq(StatutoryRuleSet.none)
    end
  end

  describe ImportPolicy do
    it "needs employees.create, salaries.create and organization-wide access" do
      expect(described_class.new(stub_user(:hr_admin), :import)).to permit_actions(%i[create template])
      expect(described_class.new(stub_user(:hr_manager, departments: [ 1 ]), :import)).to forbid_actions(%i[create template])
      expect(described_class.new(stub_user(permissions: %w[employees.create organization.access_all]), :import))
        .to forbid_action(:create)
      expect(described_class.new(stub_user(permissions: %w[salaries.create organization.access_all]), :import))
        .to forbid_action(:create)
    end
  end
end
