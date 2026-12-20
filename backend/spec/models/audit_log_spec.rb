require "rails_helper"

RSpec.describe AuditLog do
  it { is_expected.to belong_to(:user).optional }
  it { is_expected.to validate_presence_of(:action) }

  it "accepts only allowed/denied outcomes" do
    expect(described_class.new(action: "x", outcome: "maybe")).not_to be_valid
    expect(described_class.new(action: "x", outcome: "denied")).to be_valid
  end

  it "is append-only: a saved entry can't be changed or deleted" do
    log = described_class.new(action: "employees.read", outcome: "allowed")
    expect(log).not_to be_readonly
    log.save!
    expect(log).to be_readonly
    expect { log.update!(action: "other") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { log.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
