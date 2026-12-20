require "rails_helper"

RSpec.describe EmployeePolicy do
  include_context "org fixture"

  subject(:policy) { described_class.new(user, eng_in) }

  context "Super Admin" do
    let(:user) { create(:user, :super_admin) }

    it { is_expected.to permit_actions(%i[index show create update destroy export]) }
  end

  context "HR Executive in scope" do
    let(:user) { create(:user, :hr_executive, departments: [ eng ]) }

    it { is_expected.to permit_actions(%i[index show create update]) }
    it { is_expected.to forbid_action(:destroy) }
  end

  context "HR Executive out of scope" do
    let(:user) { create(:user, :hr_executive, departments: [ fin ]) }

    it { is_expected.to permit_action(:index) }
    it { is_expected.to forbid_actions(%i[show create update destroy]) }
  end

  %i[finance_manager auditor department_head].each do |role|
    context role.to_s do
      let(:user) { create(:user, role, departments: [ eng ]) }

      it { is_expected.to permit_actions(%i[index show]) }
      it { is_expected.to forbid_actions(%i[create update destroy]) }
    end
  end

  context "no roles" do
    let(:user) { create(:user, departments: [ eng ]) }

    it { is_expected.to forbid_all_actions }
    it { expect(EmployeePolicy::Scope.new(user, Employee).resolve).to be_empty }
  end

  it "requires a signed-in user" do
    expect { described_class.new(nil, eng_in) }.to raise_error(Pundit::NotAuthorizedError)
  end
end
