require "rails_helper"

RSpec.describe PayrollSettings do
  def rule_set(fy, status: "active", version: 1)
    StatutoryRuleSet.create!(country_code: "IN", financial_year: fy, version:, status:, params: PayrollFixtures.rules_params)
  end

  describe ".rule_set_for" do
    it "returns the active rule set of the date's financial year" do
      rule_set("2025-26")
      current = rule_set("2026-27")
      expect(described_class.rule_set_for(Date.new(2027, 3, 31))).to eq(current)
    end

    it "falls back to the latest active India rule set when the year has none" do
      rule_set("2024-25")
      latest = rule_set("2025-26")
      rule_set("2027-28", status: "draft")
      expect(described_class.rule_set_for(Date.new(2027, 6, 1))).to eq(latest)
    end

    it "returns nil when nothing is active" do
      rule_set("2026-27", status: "draft")
      expect(described_class.rule_set_for(Date.new(2026, 6, 1))).to be_nil
    end
  end

  describe ".rule_set_for!" do
    it "raises a payroll error naming the financial year when nothing is active" do
      expect { described_class.rule_set_for!(Date.new(2026, 6, 1)) }
        .to raise_error(Payroll::Error, "No active statutory rule set for FY 2026-27")
    end

    it "returns the rule set when there is one" do
      active = rule_set("2026-27")
      expect(described_class.rule_set_for!(Date.new(2026, 6, 1))).to eq(active)
    end
  end

  describe ".rules_for" do
    it "wraps the rule set's params in the engine's rules object" do
      active = rule_set("2026-27")
      allow(Payroll::Rules).to receive(:new).and_call_original
      expect(described_class.rules_for(Date.new(2026, 6, 1))).to be_a(Payroll::Rules)
      expect(Payroll::Rules).to have_received(:new).with(active.params)
    end
  end

  describe ".statutory_components" do
    it "maps statutory codes to component code, name and display order, skipping plain earnings" do
      PayrollFixtures.all_components!
      components = described_class.statutory_components
      expect(components.keys).to contain_exactly("pf_employee", "esi_employee", "pt", "tds", "pf_employer", "esi_employer", "gratuity")
      expect(components["tds"]).to eq(code: "TDS", name: "Income Tax (TDS)", display_order: 530)
    end
  end

  describe ".employee_data" do
    it "returns the engine's view of an employee" do
      employee = build_stubbed(:employee, employee_code: "E1", first_name: "Asha", last_name: "Iyer", work_state: "KA",
                                          tax_regime: "old", pf_opted_out: true, date_of_joining: Date.new(2026, 4, 1))
      expect(described_class.employee_data(employee)).to eq(
        id: employee.id, code: "E1", name: "Asha Iyer", work_state: "KA", tax_regime: "old", pf_opted_out: true,
        date_of_joining: Date.new(2026, 4, 1), date_of_leaving: nil
      )
    end
  end

  describe ".breakdown" do
    let(:structure) { PayrollFixtures.standard_structure! }
    let(:rules) { PayrollFixtures.rules }

    before { allow(Payroll::Breakdown).to receive(:call).and_return(:result) }

    it "passes the structure's engine data and the statutory components to the engine" do
      employee = build_stubbed(:employee, pf_opted_out: false)
      expect(described_class.breakdown(structure:, annual_ctc: 1_200_000, employee:, rules:)).to eq(:result)
      expect(Payroll::Breakdown).to have_received(:call).with(
        structure: structure.as_engine_data, annual_ctc: 1_200_000, rules:, pf_applicable: true,
        statutory_components: described_class.statutory_components
      )
    end

    it "turns PF off for an opted-out employee and accepts preloaded components" do
      employee = build_stubbed(:employee, pf_opted_out: true)
      described_class.breakdown(structure:, annual_ctc: 1, employee:, rules:, components: { "x" => {} })
      expect(Payroll::Breakdown).to have_received(:call).with(hash_including(pf_applicable: false, statutory_components: { "x" => {} }))
    end

    it "computes a real breakdown" do
      allow(Payroll::Breakdown).to receive(:call).and_call_original
      employee = build_stubbed(:employee, pf_opted_out: false)
      result = described_class.breakdown(structure:, annual_ctc: 1_200_000, employee:, rules:)
      expect(result).not_to be_nil
    end
  end
end
