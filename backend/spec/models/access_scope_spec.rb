require "rails_helper"

RSpec.describe AccessScope do
  let(:user) { create(:user) }
  let(:department) { create(:department) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:department).optional }

  it "rejects an unknown scope type" do
    scope = described_class.new(user:, scope_type: "team")
    expect(scope).not_to be_valid
    expect(scope.errors[:scope_type]).to be_present
  end

  describe "department scope" do
    it "is valid with only a department" do
      expect(described_class.new(user:, scope_type: :department, department:)).to be_valid
    end

    it "requires a department" do
      scope = described_class.new(user:, scope_type: :department)
      expect(scope).not_to be_valid
      expect(scope.errors[:department]).to include("can't be blank")
    end

    it "must not also name a country (exactly one target)" do
      scope = described_class.new(user:, scope_type: :department, department:, country_code: "IN")
      expect(scope).not_to be_valid
      expect(scope.errors[:country_code]).to include("must be blank for department scope")
    end
  end

  describe "country scope" do
    it "normalizes and accepts a two-letter country code" do
      scope = described_class.new(user:, scope_type: :country, country_code: " in ")
      expect(scope.country_code).to eq("IN")
      expect(scope).to be_valid
    end

    it "requires a two-letter country code" do
      expect(described_class.new(user:, scope_type: :country)).not_to be_valid
      scope = described_class.new(user:, scope_type: :country, country_code: "IND")
      expect(scope).not_to be_valid
      expect(scope.errors[:country_code]).to include("is invalid")
    end

    it "must not also name a department (exactly one target)" do
      scope = described_class.new(user:, scope_type: :country, country_code: "IN", department:)
      expect(scope).not_to be_valid
      expect(scope.errors[:department]).to include("must be blank for country scope")
    end
  end

  it "is backed by a database check that a scope has exactly one target" do
    expect do
      described_class.new(user:, scope_type: :country, country_code: "IN", department:).save!(validate: false)
    end.to raise_error(ActiveRecord::StatementInvalid, /access_scopes_target_matches_type/)
  end

  describe "uniqueness per user" do
    it "rejects the same department twice for one user" do
      described_class.create!(user:, scope_type: :department, department:)
      dup = described_class.new(user:, scope_type: :department, department:)
      expect(dup).not_to be_valid
      expect(dup.errors[:department_id]).to include("has already been taken")
    end

    it "rejects the same country twice for one user" do
      described_class.create!(user:, scope_type: :country, country_code: "IN")
      expect(described_class.new(user:, scope_type: :country, country_code: "in")).not_to be_valid
    end

    it "lets different users hold the same scope" do
      described_class.create!(user:, scope_type: :country, country_code: "IN")
      expect(described_class.new(user: create(:user), scope_type: :country, country_code: "IN")).to be_valid
    end

    it "is enforced by the database too, although one target column is always NULL" do
      row = { user_id: user.id, scope_type: "country", country_code: "IN", created_at: Time.current, updated_at: Time.current }
      described_class.insert_all!([ row ])
      expect { described_class.insert_all!([ row ]) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
