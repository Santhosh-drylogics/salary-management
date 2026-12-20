require "rails_helper"

RSpec.describe Payroll::TaxProjection do
  let(:rules) { PayrollFixtures.rules }
  let(:month) { { taxable: 100_000, pf_employee: 1800, pt: 200, salary_for_hra: 40_000, hra: 20_000 } }

  def project(regime: "old", declaration: {}, months_remaining: 12, ytd: {}, **opts)
    described_class.call(rules:, regime:, declaration:, months_remaining:, ytd:, current: month, future_monthly: month, **opts)
  end

  def deduction(result, label) = result.deductions.to_h[label]

  it "projects the year from year-to-date, this month and the months left" do
    r = project(regime: "new", months_remaining: 4, ytd: { taxable: 2_400_000, tds: 10_000, months: 8 })
    expect(r.projected[:taxable]).to eq(2_800_000) # 2.4M + 100k + 3 × 100k
    expect(r.taxable_income).to eq(2_725_000) # less the ₹75,000 standard deduction
    expect(r.tds_so_far).to eq(10_000)
    expect(r.monthly_tds).to be_positive
    expect(r.monthly_tds).to eq(Payroll::Money.rupees((r.annual_tax - 10_000) / 4))
    expect(r.to_h).to include(regime: "new", months_remaining: 4, tds_so_far: "10000.0")
  end

  it "never refunds tax already deducted and treats zero months left as one" do
    r = project(regime: "new", months_remaining: 0, ytd: { tds: 10_000_000 })
    expect(r.months_remaining).to eq(1)
    expect(r.monthly_tds).to eq(0)
  end

  describe "HRA exemption (old regime)" do
    it "is the least of HRA received, rent − 10% of salary and 50% of salary in a metro" do
      r = project(declaration: { monthly_rent: 25_000, metro_city: true })
      expect(deduction(r, "HRA exemption")).to eq(240_000) # HRA 240k; rent 300k − 48k; 50% of 480k
    end

    it "uses 40% of salary outside a metro" do
      r = project(declaration: { monthly_rent: 25_000, metro_city: false })
      expect(deduction(r, "HRA exemption")).to eq(192_000)
    end

    it "is never negative when rent is below 10% of salary" do
      r = project(declaration: { monthly_rent: 3000 })
      expect(deduction(r, "HRA exemption")).to be_nil
    end

    it "needs both rent and HRA" do
      expect(deduction(project, "HRA exemption")).to be_nil
      no_hra = described_class.call(rules:, regime: "old", declaration: { monthly_rent: 25_000 }, months_remaining: 12, ytd: {},
                                    current: month.merge(hra: 0), future_monthly: month.merge(hra: 0))
      expect(deduction(no_hra, "HRA exemption")).to be_nil
    end

    it "spreads rent over the months in the year when given" do
      r = project(declaration: { monthly_rent: 25_000, metro_city: true }, months_in_year: 6)
      expect(deduction(r, "HRA exemption")).to eq(102_000) # rent 150k − 48k
    end

    it "is not offered under the new regime" do
      r = project(regime: "new", declaration: { monthly_rent: 25_000 })
      expect(deduction(r, "HRA exemption")).to be_nil
      expect(deduction(r, "Professional tax")).to be_nil
    end
  end

  describe "declared deductions" do
    it "adds employee PF to 80C, caps categories at their limits and labels them briefly" do
      r = project(declaration: { items: { "80C" => 100_000, "80D" => 90_000, "80E" => 300_000, "80TTA" => 0 } })
      expect(deduction(r, "80C")).to eq(121_600) # 100k + 12 × 1,800 PF
      expect(deduction(r, "80D")).to eq(75_000)
      expect(deduction(r, "80E")).to eq(300_000)
      expect(r.deductions.map(&:first)).not_to include("80TTA")
      expect(deduction(r, "Professional tax")).to eq(2400)
    end

    it "keeps professional tax a whole paise amount when a yearly figure is spread over months" do
      spread = month.merge(pt: Payroll::Money.d(2500) / 12)
      r = described_class.call(rules:, regime: "old", declaration: {}, months_remaining: 12, ytd: {},
                               current: spread, future_monthly: spread)
      expect(deduction(r, "Professional tax").to_s("F")).to eq("2500.0")
    end

    it "caps 80C including PF" do
      expect(deduction(project(declaration: { items: { "80C" => 150_000 } }), "80C")).to eq(150_000)
    end

    it "ignores old-regime categories under the new regime" do
      r = project(regime: "new", declaration: { items: { "80C" => 100_000 } })
      expect(r.deductions.map(&:first)).to eq([ "Standard deduction" ])
    end
  end

  it "never lets deductions push taxable income below zero" do
    tiny = { taxable: 1000, pf_employee: 0, pt: 0, salary_for_hra: 0, hra: 0 }
    r = described_class.call(rules:, regime: "old", declaration: nil, months_remaining: 1, ytd: {}, current: tiny, future_monthly: tiny)
    expect(r.taxable_income).to eq(0)
    expect(deduction(r, "Standard deduction")).to eq(1000)
    expect(r.trace.last).to match(/remaining 0.0 over 1 month/)
  end
end
