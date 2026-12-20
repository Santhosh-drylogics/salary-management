require "rails_helper"

RSpec.describe CompensationSerializer do
  let(:employee) { stub_employee }
  let(:proposer) { build_stubbed(:user, name: "Priya Proposer") }

  it "serializes an approved compensation with its structure and people" do
    structure = SalaryStructure.new(id: 7, name: "Standard India", version: 3)
    approver = build_stubbed(:user, name: "Arun Approver")
    approved_at = Time.zone.parse("2026-04-02 10:00")
    compensation = build_stubbed(:compensation, :approved, employee:, annual_ctc: BigDecimal("1000000"), currency: "INR",
                                                           salary_structure: structure, created_by: proposer,
                                                           approved_by: approver, approved_at:)

    expect(described_class.new(compensation).as_json).to eq(
      id: compensation.id, employee_id: employee.id, annual_ctc: "1000000.0", monthly_ctc: "83333.33",
      currency: "INR", effective_from: Date.new(2026, 4, 1), status: "approved",
      salary_structure: { id: 7, name: "Standard India", version: 3 },
      created_by: { id: proposer.id, name: "Priya Proposer" },
      approved_by: { id: approver.id, name: "Arun Approver" },
      approved_at:
    )
  end

  it "leaves the structure and approver nil for a pending compensation without a structure" do
    compensation = build_stubbed(:compensation, employee:, salary_structure: nil, created_by: proposer, currency: "USD")

    json = described_class.new(compensation).as_json
    expect(json).to include(status: "pending", salary_structure: nil, approved_by: nil, approved_at: nil, currency: "USD")
  end

  it "leaves the creator nil when unknown" do
    compensation = build_stubbed(:compensation, employee:, salary_structure: nil, created_by: nil)
    expect(described_class.new(compensation).as_json[:created_by]).to be_nil
  end
end
