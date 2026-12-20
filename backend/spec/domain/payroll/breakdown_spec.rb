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
end
