require "rails_helper"

RSpec.describe "Statutory calculators" do
  let(:rules) { PayrollFixtures.rules }

  describe Payroll::Statutory::ProvidentFund do
    it "caps the PF wage at ₹15,000 and splits EPS/EPF" do
      r = described_class.call(pf_wage: 40_000, rules:, applicable: true)
      expect([ r.employee, r.employer, r.eps, r.epf_employer ]).to eq([ 1800, 1800, 1250, 550 ])
    end

    it "uses the actual wage below the ceiling" do
      expect(described_class.call(pf_wage: 9_000, rules:, applicable: true).employee).to eq(1080)
    end

    it "contributes on the actual wage when the rule set says so" do
      actual = Payroll::Rules.new(PayrollFixtures.rules_params.deep_merge("pf" => { "contribute_on_actual_wage" => true }))
      expect(described_class.call(pf_wage: 40_000, rules: actual, applicable: true).employee).to eq(4800)
    end

    it "is zero when opted out" do
      expect(described_class.call(pf_wage: 40_000, rules:, applicable: false).employee).to eq(0)
    end
  end

  describe Payroll::Statutory::EmployeeStateInsurance do
    it "rounds contributions up and applies within the ceiling" do
      r = described_class.call(esi_wage: 15_968, full_month_gross: 15_968, period_start_gross: nil, rules:)
      expect([ r.employee, r.employer ]).to eq([ 120, 519 ])
    end

    it "is not applicable above the ceiling" do
      expect(described_class.call(esi_wage: 30_000, full_month_gross: 30_000, period_start_gross: nil, rules:).covered).to be false
    end

    it "keeps cover until the contribution period ends after a raise crosses the ceiling" do
      r = described_class.call(esi_wage: 23_000, full_month_gross: 23_000, period_start_gross: 19_000, rules:)
      expect(r.covered).to be true
      expect(r.employee).to eq(173)
    end

    it "knows the contribution periods" do
      expect(described_class.contribution_period_start(Date.new(2026, 9, 1))).to eq(Date.new(2026, 4, 1))
      expect(described_class.contribution_period_start(Date.new(2027, 2, 1))).to eq(Date.new(2026, 10, 1))
      expect(described_class.contribution_period_start(Date.new(2026, 11, 1))).to eq(Date.new(2026, 10, 1))
    end
  end

  describe Payroll::Statutory::ProfessionalTax do
    it "applies Karnataka's slab with the higher February amount" do
      expect(described_class.call(state: "KA", month: 5, gross: 30_000, rules:).amount).to eq(200)
      expect(described_class.call(state: "KA", month: 2, gross: 30_000, rules:).amount).to eq(300)
      expect(described_class.call(state: "KA", month: 5, gross: 20_000, rules:).amount).to eq(0)
      expect(described_class.annual(state: "KA", gross: 30_000, rules:)).to eq(2500)
    end

    it "applies Maharashtra's slabs" do
      expect(described_class.call(state: "MH", month: 5, gross: 9_000, rules:).amount).to eq(175)
      expect(described_class.call(state: "MH", month: 5, gross: 7_000, rules:).amount).to eq(0)
    end

    it "deducts Tamil Nadu's half-yearly PT only in the configured months" do
      expect(described_class.call(state: "TN", month: 5, gross: 50_000, rules:).amount).to eq(0)
      expect(described_class.call(state: "TN", month: 9, gross: 50_000, rules:).amount).to eq(1250)
    end

    it "is zero for states without PT rules" do
      expect(described_class.call(state: "DL", month: 5, gross: 90_000, rules:).amount).to eq(0)
      expect(described_class.call(state: nil, month: 5, gross: 90_000, rules:).trace).to eq([ "PT: no rule for state (not set)" ])
    end

    it "is zero when no slab matches the gross" do
      expect(described_class.slab([ { "from" => 1000, "to" => nil, "amount" => 200 } ], BigDecimal(500))).to eq(0)
    end
  end

  describe Payroll::Statutory::IncomeTax do
    def tax(income, regime) = described_class.call(taxable_income: income, regime:, rules:).total

    it "gives full rebate up to ₹12 lakh under the new regime" do
      expect(tax(1_200_000, "new")).to eq(0)
    end

    it "applies marginal relief just above ₹12 lakh (new regime)" do
      expect(tax(1_210_000, "new")).to eq(10_400) # 10,000 + 4% cess
    end

    it "computes new-regime slab tax with cess" do
      # 4-8L 20,000 + 8-12L 40,000 + 12-16L 60,000 + 16-20L 80,000 + 20-24L 100,000 + 6L @30% 180,000 = 480,000
      expect(tax(3_000_000, "new")).to eq(499_200)
    end

    it "computes old-regime tax with the ₹5 lakh rebate" do
      expect(tax(500_000, "old")).to eq(0)
      expect(tax(1_000_000, "old")).to eq(117_000) # 12,500 + 100,000 = 112,500 + 4%
    end

    it "applies surcharge with marginal relief just above ₹50 lakh" do
      at_limit = described_class.call(taxable_income: 5_000_000, regime: "new", rules:)
      above = described_class.call(taxable_income: 5_010_000, regime: "new", rules:)
      pre_cess = ->(r) { r.slab_tax - r.rebate + r.surcharge }
      expect(pre_cess.call(above) - pre_cess.call(at_limit)).to be <= 10_000
      expect(above.surcharge).to be_positive
    end

    it "applies the higher surcharge band above ₹1 crore with relief from the previous band" do
      at_limit = described_class.call(taxable_income: 10_000_000, regime: "new", rules:)
      above = described_class.call(taxable_income: 10_010_000, regime: "new", rules:)
      pre_cess = ->(r) { r.slab_tax - r.rebate + r.surcharge }
      expect(at_limit.surcharge).to eq((at_limit.slab_tax * 0.10).round)
      expect(pre_cess.call(above) - pre_cess.call(at_limit)).to be <= 10_000
      expect(above.trace).to include(a_string_starting_with("Surcharge"))
    end
  end
end
