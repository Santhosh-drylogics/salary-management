require "rails_helper"

RSpec.describe "Roles and permissions" do
  describe Role, type: :model do
    subject { described_class.new(key: "custom_role", name: "Custom") }

    it { is_expected.to have_many(:permissions).through(:role_permissions) }
    it { is_expected.to have_many(:users).through(:user_roles) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:key) }
    it { is_expected.to validate_uniqueness_of(:key) }

    it "requires a snake_case key" do
      expect(described_class.new(key: "Custom-Role", name: "X")).not_to be_valid
      expect(described_class.new(key: "1role", name: "X")).not_to be_valid
      expect(described_class.new(key: "role_2", name: "X")).to be_valid
    end
  end

  describe Permission, type: :model do
    it { is_expected.to have_many(:roles).through(:role_permissions) }

    it "only accepts keys from the access-control matrix, once" do
      expect(described_class.new(key: "made.up")).not_to be_valid
      expect(described_class.new(key: AccessControl::Matrix::ORG_WIDE)).not_to be_valid # seeded already
      blank = described_class.new(key: "")
      expect(blank).not_to be_valid
      expect(blank.errors[:key]).to include("can't be blank")
    end
  end

  describe RolePermission, type: :model do
    it "links a permission to a role only once" do
      role = Role.create!(key: "temp", name: "Temp")
      permission = Permission.find_by!(key: AccessControl::Matrix::ORG_WIDE)
      described_class.create!(role:, permission:)
      dup = described_class.new(role:, permission:)
      expect(dup).not_to be_valid
      expect(dup.errors[:permission_id]).to include("has already been taken")
    end
  end

  describe UserRole, type: :model do
    it "gives a user a role only once" do
      user = create(:user, :auditor)
      dup = described_class.new(user:, role: user.roles.first)
      expect(dup).not_to be_valid
      expect(dup.errors[:role_id]).to include("has already been taken")
    end
  end
end
