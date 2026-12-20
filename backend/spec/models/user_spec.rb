require "rails_helper"

RSpec.describe User do
  subject { build(:user) }

  it { is_expected.to have_many(:roles).through(:user_roles) }
  it { is_expected.to have_many(:access_scopes).dependent(:destroy) }
  it { is_expected.to have_many(:sessions).dependent(:delete_all) }
  it { is_expected.to have_one(:employee).dependent(:nullify) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to have_secure_password }

  it "normalizes email and keeps it unique regardless of case" do
    create(:user, email: "a@example.com")
    user = build(:user, email: "  A@Example.com ")
    expect(user.email).to eq("a@example.com")
    expect(user).not_to be_valid
    expect(user.errors[:email]).to include("has already been taken")
    expect(build(:user, email: "nope")).not_to be_valid
  end

  it "requires a password of at least 8 characters, but not on unrelated updates" do
    expect(build(:user, password: "short")).not_to be_valid
    user = create(:user)
    expect(User.find(user.id).update(name: "Renamed")).to be true
  end

  describe "#permission?" do
    it "is true for permissions granted through the user's roles" do
      user = create(:user, :department_head)
      expect(user.permission?("employees.read")).to be true
      expect(user.permission?(:"salaries.read")).to be true
      expect(user.permission?("employees.delete")).to be false
    end

    it "is false for every permission when the user is inactive" do
      user = create(:user, :super_admin, active: false)
      expect(user.permission?("employees.read")).to be false
    end

    it "loads the permission keys once and reloads them on #reload" do
      user = create(:user, :department_head)
      queries = 0
      counter = ->(*, p) { queries += 1 unless p[:name] == "SCHEMA" || p[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        3.times { user.permission?("employees.read") }
      end
      expect(queries).to eq(1)

      user.roles = [ Role.find_by!(key: "auditor") ]
      expect(user.permission?("audit_logs.read")).to be false # memoised
      expect(user.reload.permission?("audit_logs.read")).to be true
    end
  end

  describe "#org_wide?" do
    it "is true only with organization.access_all" do
      expect(create(:user, :auditor).org_wide?).to be true
      expect(create(:user, :hr_manager).org_wide?).to be false
    end
  end

  describe "#access_scope_resolver" do
    it "is memoised for the user and rebuilt after #reload" do
      user = create(:user)
      resolver = user.access_scope_resolver
      expect(resolver).to be_a(AccessControl::ScopeResolver)
      expect(user.access_scope_resolver).to be(resolver)
      expect(user.reload.access_scope_resolver).not_to be(resolver)
    end
  end
end
