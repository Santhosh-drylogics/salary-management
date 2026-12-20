require "rails_helper"

RSpec.describe Payroll::Breakdown do
  let(:rules) { PayrollFixtures.rules }
  let(:structure) { PayrollFixtures.engine_structure }

  def amounts(result) = (result.earnings + result.employer_contributions).to_h { |l| [ l.code, l.amount ] }

  it "splits ₹12,00,000 into components that add up to exactly the CTC" do
    result = described_class.call(structure:, annual_ctc: 1_200_000, rules:)
    expect(amounts(result)).to eq(
      "BASIC" => 480_000, "HRA" => 240_000, "CONV" => 19_200, "SPECIAL" => 416_112, "PF_ER" => 21_600, "GRATUITY" => 23_088
    )
  end

  it "property: for 1,000 random CTCs the components sum to the CTC and none is negative" do
    rng = Random.new(42)
    1000.times do
      ctc = rng.rand(150_000..15_000_000)
      result = described_class.call(structure:, annual_ctc: ctc, rules:)
      expect(result.annual_gross + result.annual_employer_contributions).to eq(ctc)
      expect(amounts(result).values).to all(be >= 0)
    end
  end

  it "carves employer ESI out of the CTC for an ESI-eligible salary" do
    result = described_class.call(structure:, annual_ctc: 216_000, rules:)
    expect(result.employer_contributions.map(&:code)).to include("ESI_ER")
    expect(result.monthly_gross).to be <= 21_000
    expect(result.annual_gross + result.annual_employer_contributions).to eq(216_000)
  end

  it "skips employer PF when the employee has opted out" do
    result = described_class.call(structure:, annual_ctc: 1_200_000, rules:, pf_applicable: false)
    expect(result.employer_contributions.map(&:code)).not_to include("PF_ER")
  end

  it "puts employer contributions on top when the CTC excludes them" do
    result = described_class.call(structure: PayrollFixtures.engine_structure(includes_er: false), annual_ctc: 1_200_000, rules:)
    expect(result.annual_gross).to eq(1_200_000)
    expect(result.annual_employer_contributions).to be_positive
  end

  it "explains when fixed components exceed the CTC" do
    expect { described_class.call(structure:, annual_ctc: 20_000, rules:) }.to raise_error(Payroll::Error, /exceed it/)
  end

  describe "invalid input" do
    it "needs a positive CTC" do
      expect { described_class.call(structure:, annual_ctc: 0, rules:) }.to raise_error(Payroll::Error, "CTC must be greater than zero")
    end

    it "needs exactly one balancing component" do
      no_balancing = structure.merge(components: structure[:components].reject { |c| c[:calc_type] == "balancing" })
      expect { described_class.call(structure: no_balancing, annual_ctc: 1_200_000, rules:) }
        .to raise_error(Payroll::Error, "Structure needs exactly one balancing component")
    end

    it "rejects an unknown calculation type" do
      odd = structure.merge(components: [ structure[:components][0].merge(calc_type: "per_hour") ] + structure[:components][3..])
      expect { described_class.call(structure: odd, annual_ctc: 1_200_000, rules:) }
        .to raise_error(Payroll::Error, "BASIC: unknown calculation type per_hour")
    end

    it "needs a percentage base to come first" do
      reordered = structure.merge(components: structure[:components].values_at(1, 0, 2, 3))
      expect { described_class.call(structure: reordered, annual_ctc: 1_200_000, rules:) }
        .to raise_error(Payroll::Error, "HRA: base component BASIC must come first")
    end
  end

  it "contributes employer PF on the actual wage when the rule set says so" do
    actual = Payroll::Rules.new(PayrollFixtures.rules_params.deep_merge("pf" => { "contribute_on_actual_wage" => true }))
    result = described_class.call(structure:, annual_ctc: 1_200_000, rules: actual)
    expect(amounts(result)["PF_ER"]).to eq(57_600) # 12% of ₹40,000 Basic × 12
    expect(result.trace).to include(a_string_starting_with("Employer PF = 12% of 40000.0"))
  end

  it "accrues no gratuity when the rate is zero or there is no PF wage" do
    no_gratuity = Payroll::Rules.new(PayrollFixtures.rules_params.merge("gratuity" => { "rate" => 0 }))
    expect(amounts(described_class.call(structure:, annual_ctc: 1_200_000, rules: no_gratuity))).not_to have_key("GRATUITY")
    no_pf_wage = structure.deep_merge(components: structure[:components].map { |c| c.deep_merge(component: { pf_wage: false }) })
    result = described_class.call(structure: no_pf_wage, annual_ctc: 1_200_000, rules:)
    expect(result.employer_contributions).to be_empty
    expect(result.annual_gross).to eq(1_200_000)
  end

  it "fills in component defaults and offers monthly helpers" do
    bare = { components: [ { component: { code: "BASE", name: "Base" }, calc_type: "balancing", value: 0 } ] }
    result = described_class.call(structure: bare, annual_ctc: 600_000, rules:)
    line = result.earning("BASE")
    expect([ line.taxable, line.display_order, line.pf_wage, line.esi_wage, line.prorate_on_lop ]).to eq([ true, 100, false, true, true ])
    expect(result.monthly(line)).to eq(50_000)
    expect(result.monthly_gross).to eq(50_000)
    expect(result.earning("NOPE")).to be_nil
  end
end
