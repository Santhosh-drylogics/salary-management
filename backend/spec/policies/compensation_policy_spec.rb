require "rails_helper"

RSpec.describe CompensationPolicy do
  include_context "org fixture"

  subject(:policy) { described_class.new(user, compensation) }

  let(:compensation) { create(:compensation, employee: eng_in) }

  context "HR Manager in scope" do
    let(:user) { create(:user, :hr_manager, departments: [ eng ]) }

    it { is_expected.to permit_actions(%i[show breakdown create update destroy approve]) }
  end

  context "HR Manager out of scope" do
    let(:user) { create(:user, :hr_manager, departments: [ fin ]) }

    it { is_expected.to forbid_actions(%i[show breakdown create update approve]) }
  end

  context "HR Manager approving their own proposal" do
    let(:user) { create(:user, :hr_manager, departments: [ eng ]) }
    let(:compensation) { create(:compensation, employee: eng_in, created_by: user) }

    it { is_expected.to forbid_action(:approve) }
  end

  context "already approved compensation" do
    let(:user) { create(:user, :super_admin) }
    let(:compensation) { create(:compensation, :approved, employee: eng_in) }

    it { is_expected.to forbid_actions(%i[update destroy approve]) }
    it { is_expected.to permit_actions(%i[show breakdown]) }
  end

  %i[hr_executive finance_manager department_head auditor].each do |role|
    context "#{role} (read-only for compensation)" do
      let(:user) { create(:user, role, departments: [ eng ]) }

      it { is_expected.to permit_action(:show) }
      it { is_expected.to forbid_actions(%i[create update approve]) }
    end
  end

  context "user without roles" do
    let(:user) { create(:user, departments: [ eng ]) }

    it { is_expected.to forbid_all_actions }
  end
end
