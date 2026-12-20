require "rails_helper"

RSpec.describe "Payroll value objects" do
  describe Payroll::Money do
    it "converts to BigDecimal, keeping BigDecimals as they are" do
      d = BigDecimal("1.5")
      expect(described_class.d(d)).to be(d)
      expect(described_class.d(2)).to eq(BigDecimal("2"))
      expect(described_class.d("2.25")).to eq(BigDecimal("2.25"))
    end

    it "rounds to rupees half up, ceils and rounds to paise" do
      expect(described_class.rupees("2.5")).to eq(3)
      expect(described_class.rupees("2.49")).to eq(2)
      expect(described_class.ceil_rupees("2.01")).to eq(3)
      expect(described_class.paise("1.005")).to eq(BigDecimal("1.01"))
    end

    it "takes percentages and sums mixed values exactly" do
      expect(described_class.pct(1000, "12.5")).to eq(125)
      expect(described_class.sum([ "0.1", 0.2.to_d, 1 ])).to eq(BigDecimal("1.3"))
      expect(described_class.sum([])).to eq(described_class::ZERO)
    end
  end

  describe Payroll::Rules do
    let(:rules) { described_class.new(pf: { employee_rate: 12 }, esi: {}, income_tax: { regimes: { new: { slabs: [] } } }) }

    it "stringifies and freezes the params" do
      expect(rules.params.keys).to include("pf")
      expect(rules.params).to be_frozen
      expect(rules.dig(:pf, :employee_rate)).to eq(12)
    end

    it "falls back to defaults for missing sections" do
      expect(rules.proration_basis).to eq("calendar")
      expect(rules.gratuity_rate).to eq(0)
      expect(rules.num(:missing)).to eq(0)
      expect(rules.cess_rate).to eq(0)
      expect(rules.declaration_categories).to eq({})
      expect(rules.hra).to eq({})
      expect(rules).not_to be_unverified
    end

    it "requires pf and esi sections" do
      expect(rules.pf).to eq("employee_rate" => 12)
      expect { described_class.new({}).esi }.to raise_error(KeyError)
    end

    it "looks up PT by state, nil without a state" do
      full = PayrollFixtures.rules
      expect(full.professional_tax("KA")).to include("frequency" => "monthly")
      expect(full.professional_tax(nil)).to be_nil
      expect(full.professional_tax("DL")).to be_nil
    end

    it "explains a missing income-tax regime" do
      expect(rules.regime(:new)).to eq("slabs" => [])
      expect { rules.regime(:flat) }.to raise_error(Payroll::Error, "No income-tax rules for the flat regime")
    end
  end

  describe Payroll::Line do
    let(:line) { described_class.build(code: "BASIC", name: "Basic", kind: "earning", amount: "100.5", taxable: true) }

    it "builds with defaults and a BigDecimal amount" do
      expect(line.amount).to eq(BigDecimal("100.5"))
      expect([ line.display_order, line.pf_wage, line.esi_wage, line.prorate_on_lop ]).to eq([ 100, false, false, true ])
    end

    it "copies with a new amount" do
      copy = line.with_amount(7)
      expect(copy.amount).to eq(7)
      expect(copy.code).to eq("BASIC")
      expect(line.amount).to eq(BigDecimal("100.5"))
    end

    it "knows its kind" do
      expect(line).to be_earning
      expect(line).not_to be_deduction
      expect(line.with(kind: "deduction")).to be_deduction
      expect(line.with(kind: "employer_contribution")).to be_employer_contribution
    end

    it "serializes for storage with the amount as a string" do
      expect(line.to_h).to eq(code: "BASIC", name: "Basic", kind: "earning", amount: "100.5", taxable: true, display_order: 100)
    end
  end

  describe Payroll::StatutoryComponents do
    it "builds a statutory line from the defaults" do
      line = described_class.line("pf_employee", 1800)
      expect([ line.code, line.name, line.kind, line.amount, line.display_order ])
        .to eq([ "PF_EE", "Provident Fund (employee)", "deduction", 1800, 500 ])
      expect(described_class.line("gratuity", 1).kind).to eq("employer_contribution")
    end

    it "applies configured overrides, ignoring nil values" do
      line = described_class.line("tds", 10, { "tds" => { "code" => "IT", "name" => nil, "display_order" => 999 } })
      expect([ line.code, line.name, line.display_order ]).to eq([ "IT", "Income Tax (TDS)", 999 ])
    end

    it "rejects unknown statutory codes" do
      expect { described_class.line("lwf", 1) }.to raise_error(KeyError)
    end
  end

  it "has a calculation error type" do
    expect(Payroll::Error.new("x")).to be_a(StandardError)
  end
end
