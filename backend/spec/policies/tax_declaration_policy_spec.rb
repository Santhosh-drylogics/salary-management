require "rails_helper"

RSpec.describe TaxDeclarationPolicy do
  let(:eng) { build_stubbed(:department) }
  let(:fin) { build_stubbed(:department) }
  let(:declaration) { TaxDeclaration.new(id: 1, employee: stub_employee(department: eng)) }

  it "lets tax_declarations.read holders list and view in-scope declarations" do
    user = stub_user(:hr_executive, departments: [ eng ])
    expect(described_class.new(user, declaration)).to permit_actions(%i[index show])
    expect(described_class.new(user, declaration)).to forbid_actions(%i[create update])
  end

  it "lets tax_declarations.manage holders enter in-scope declarations" do
    expect(described_class.new(stub_user(:hr_manager, departments: [ eng ]), declaration))
      .to permit_actions(%i[index show create update])
  end

  it "refuses out-of-scope employees" do
    expect(described_class.new(stub_user(:hr_manager, departments: [ fin ]), declaration))
      .to forbid_actions(%i[show create update])
  end

  it "refuses users without tax permissions" do
    expect(described_class.new(stub_user(:department_head, departments: [ eng ]), declaration))
      .to forbid_actions(%i[index show create update])
  end

  it "refuses record checks on something that is not a declaration" do
    expect(described_class.new(stub_user(:super_admin), TaxDeclaration)).to forbid_actions(%i[show create update])
  end

  describe "Scope" do
    def resolve(user) = described_class::Scope.new(user, TaxDeclaration).resolve

    it "is empty without tax_declarations.read" do
      expect(resolve(stub_user(:department_head))).to eq(TaxDeclaration.none)
    end

    it "returns everything to organization-wide readers" do
      expect(resolve(stub_user(:auditor))).to be(TaxDeclaration)
    end

    it "restricts scoped readers to declarations of employees in scope" do
      expect(resolve(stub_user(:hr_manager, departments: [ eng ])).to_sql)
        .to include('"tax_declarations"."employee_id" IN (SELECT "employees"."id"')
    end
  end
end
