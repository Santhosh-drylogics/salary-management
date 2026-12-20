require "rails_helper"

RSpec.describe ApplicationPolicy do
  let(:user) { stub_user(:super_admin) }

  it "denies every action by default, even to Super Admin" do
    expect(described_class.new(user, Object.new)).to forbid_actions(%i[index show new create update destroy])
  end

  it "exposes the user and record" do
    record = Object.new
    policy = described_class.new(user, record)
    expect([ policy.user, policy.record ]).to eq([ user, record ])
  end

  it "requires a signed-in user" do
    expect { described_class.new(nil, Object.new) }.to raise_error(Pundit::NotAuthorizedError, "must be signed in")
  end

  describe "Scope" do
    it "is empty by default" do
      expect(described_class::Scope.new(user, Employee).resolve).to eq(Employee.none)
    end

    it "requires a signed-in user" do
      expect { described_class::Scope.new(nil, Employee) }.to raise_error(Pundit::NotAuthorizedError, "must be signed in")
    end
  end
end
