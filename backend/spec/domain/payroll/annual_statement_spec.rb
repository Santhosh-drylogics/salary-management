require "rails_helper"

RSpec.describe Payroll::AnnualStatement do
  let(:rules) { PayrollFixtures.rules }

  def breakdown(ctc) = Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: ctc, rules:)
  def rows(result, kind) = result.section(kind).to_h { |r| [ r.code, r.annual ] }

  describe "₹12 lakh CTC, Karnataka, new regime" do
    subject(:result) { described_class.call(breakdown: breakdown(1_200_000), rules:, employee: { "work_state" => "KA", "tax_regime" => "new" }) }

    it "lists earnings and employer contributions per month and per year" do
      expect(rows(result, "earning")).to eq("BASIC" => 480_000, "HRA" => 240_000, "CONV" => 19_200, "SPECIAL" => 416_112)
      expect(rows(result, "employer_contribution")).to eq("PF_ER" => 21_600, "GRATUITY" => 23_088)
      basic = result.section("earning").first
      expect([ basic.monthly, basic.annual ]).to eq([ 40_000, 480_000 ])
    end

    it "estimates statutory deductions, leaving out zero ones (no TDS under the rebate)" do
      expect(rows(result, "deduction")).to eq("PF_EE" => 21_600, "PT" => 2500)
      expect(result.section("deduction").last.monthly).to eq(BigDecimal("208.33"))
      expect(result.tax).to include(regime: "new", annual_tax: "0.0", months_remaining: 12)
    end

    it "totals gross, CTC, deductions and net pay" do
      expect(result.annual_ctc).to eq(1_200_000)
      expect(result.totals[:ctc]).to eq(monthly: 100_000, annual: 1_200_000)
      expect(result.totals[:gross]).to eq(monthly: 96_276, annual: 1_155_312)
      expect(result.totals[:employer_contributions][:annual]).to eq(44_688)
      expect(result.totals[:deductions][:annual]).to eq(24_100)
      expect(result.totals[:net_pay]).to eq(monthly: BigDecimal("94267.67"), annual: 1_131_212)
    end

    it "explains every step and flags unverified rules" do
      expect(result.trace).to include(a_string_starting_with("SPECIAL = CTC"), a_string_starting_with("PF wage"),
                                      a_string_starting_with("Projected taxable salary"))
      expect(result.unverified).to be true
    end
  end

  it "uses the declaration's regime, HRA and 80C, and the configured statutory names" do
    result = described_class.call(
      breakdown: breakdown(3_000_000), rules:, employee: { work_state: "KA", tax_regime: "new" },
      declaration: { "regime" => "old", "items" => { "80C" => 100_000 }, "monthly_rent" => 30_000, "metro_city" => true },
      statutory_components: { "tds" => { "code" => "IT", "name" => "Income tax", "display_order" => nil } }
    )
    expect(result.tax[:regime]).to eq("old")
    expect(result.tax[:deductions].map { |d| d[:label] }).to eq([ "Standard deduction", "HRA exemption", "Professional tax", "80C" ])
    tds = result.section("deduction").find { |r| r.code == "IT" }
    expect([ tds.name, tds.annual ]).to eq([ "Income tax", 587_053 ])
  end

  it "applies ESI for a low salary and skips PF and PT when not applicable" do
    result = described_class.call(breakdown: breakdown(216_000), rules:, employee: { work_state: nil, pf_opted_out: true })
    expect(rows(result, "deduction")).to eq("ESI_EE" => 1464)
    expect(rows(result, "employer_contribution").keys).to include("ESI_ER")
  end

  it "defaults to the new regime" do
    expect(described_class.call(breakdown: breakdown(1_200_000), rules:, employee: {}).tax[:regime]).to eq("new")
  end
end
