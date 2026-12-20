require "rails_helper"

RSpec.describe Breakdowns::Statement do
  include_context "payroll setup"

  let(:employee) { create(:employee, work_state: "KA", tax_regime: "new") }

  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  it "breaks the CTC down with estimated deductions under the rules in force" do
    statement = described_class.call(employee:, annual_ctc: 1_200_000, structure:)

    expect(statement).to be_a(Payroll::AnnualStatement::Result)
    expect(statement.annual_ctc).to eq(1_200_000)
    basic = statement.rows.find { |r| r.code == "BASIC" }
    expect([ basic.monthly, basic.annual ]).to eq([ 40_000, 480_000 ])
    expect(statement.section("deduction").map(&:code)).to include("PF_EE", "PT")
    expect(statement.totals[:ctc][:annual]).to eq(1_200_000)
    expect(statement.tax[:regime]).to eq("new")
    expect(statement.unverified).to be true
  end

  it "uses the employee's tax declaration for the date's financial year" do
    employee.tax_declarations.create!(financial_year: "2026-27", regime: "old", items: { "80C" => "150000" })
    employee.tax_declarations.create!(financial_year: "2027-28", regime: "new")

    tax = described_class.call(employee:, annual_ctc: 1_200_000, structure:).tax
    expect(tax[:regime]).to eq("old")
    expect(tax[:deductions].map { |d| d[:amount] }).to include("150000.0")
  end

  it "uses the rule set for the given date" do
    expect(PayrollSettings).to receive(:rules_for).with(Date.new(2026, 4, 1)).and_call_original
    described_class.call(employee:, annual_ctc: 600_000, structure:, date: Date.new(2026, 4, 1))
  end

  it "needs a salary structure" do
    expect { described_class.call(employee:, annual_ctc: 1, structure: nil) }
      .to raise_error(Payroll::Error, "A salary structure is needed for a breakdown")
  end

  describe ".for_compensation" do
    it "uses today for a compensation already in force" do
      comp = create(:compensation, :approved, employee:, annual_ctc: 900_000, effective_from: Date.new(2026, 4, 1))
      expect(described_class).to receive(:call)
        .with(employee:, annual_ctc: 900_000, structure: comp.salary_structure, date: Date.new(2026, 6, 15)).and_return(:ok)
      expect(described_class.for_compensation(comp)).to eq(:ok)
    end

    it "uses the effective date for a future compensation" do
      comp = create(:compensation, employee:, effective_from: Date.new(2027, 4, 1))
      employee.tax_declarations.create!(financial_year: "2027-28", regime: "old")

      expect(described_class.for_compensation(comp).tax[:regime]).to eq("old")
    end
  end
end
