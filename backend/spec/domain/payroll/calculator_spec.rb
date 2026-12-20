require "rails_helper"

RSpec.describe Payroll::Calculator do
  let(:rules) { PayrollFixtures.rules }
  let(:breakdown) { Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: 1_200_000, rules:) }
  let(:employee) do
    { id: 1, code: "E1", name: "Test", work_state: "KA", tax_regime: "new", pf_opted_out: false,
      date_of_joining: Date.new(2024, 1, 1), date_of_leaving: nil }
  end

  def calc(period: Date.new(2026, 4, 1), **overrides)
    segments = overrides.delete(:segments) || [ { from: Date.new(2026, 4, 1), to: nil, breakdown:, compensation_id: 1 } ]
    described_class.call(described_class::Context.build(period:, employee:, segments:, rules:, **overrides))
  end

  it "pays a full month: earnings, PF, PT and net" do
    r = calc
    expect(r.amount("BASIC")).to eq(40_000)
    expect(r.amount("SPECIAL")).to eq(34_676)
    expect(r.gross).to eq(96_276)
    expect(r.amount("PF_EE")).to eq(1800)
    expect(r.amount("PT")).to eq(200)
    expect(r.amount("TDS")).to eq(0) # ₹11.55L projected − ₹75k standard deduction ≤ ₹12L → rebate
    expect(r.net_pay).to eq(r.gross - r.total_deductions)
    expect(r.employer_cost).to eq(r.gross + r.amount("PF_ER") + r.amount("GRATUITY"))
  end

  it "prorates loss of pay on a calendar basis" do
    r = calc(lop_days: 3) # 27 of 30 April days
    expect(r.paid_days).to eq(27)
    expect(r.amount("BASIC")).to eq(36_000)
  end

  it "prorates on a fixed 30-day basis when configured" do
    rules30 = Payroll::Rules.new(PayrollFixtures.rules_params.deep_merge("proration" => { "basis" => "fixed_30" }))
    r = described_class.call(described_class::Context.build(
      period: Date.new(2026, 5, 1), employee:, rules: rules30, lop_days: 3,
      segments: [ { from: Date.new(2026, 4, 1), to: nil, breakdown:, compensation_id: 1 } ]
    ))
    expect(r.paid_days).to eq(27)
    expect(r.amount("BASIC")).to eq(36_000)
  end

  it "prorates a mid-month joiner" do
    r = calc(period: Date.new(2026, 8, 1), employee: employee.merge(date_of_joining: Date.new(2026, 8, 18)),
             segments: [ { from: Date.new(2026, 8, 18), to: nil, breakdown:, compensation_id: 1 } ])
    expect(r.paid_days).to eq(14)
    expect(r.amount("BASIC")).to eq((40_000 * 14 / 31.0).round)
  end

  it "prorates a leaver up to the last working day" do
    r = calc(employee: employee.merge(date_of_leaving: Date.new(2026, 4, 10)))
    expect(r.paid_days).to eq(10)
  end

  it "splits a mid-month revision into segments" do
    higher = Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: 2_400_000, rules:)
    r = calc(segments: [ { from: Date.new(2026, 4, 1), to: Date.new(2026, 4, 15), breakdown:, compensation_id: 1 },
                         { from: Date.new(2026, 4, 16), to: nil, breakdown: higher, compensation_id: 2 } ])
    expect(r.amount("BASIC")).to eq(60_000) # 15 days @ 40k + 15 days @ 80k
  end

  it "adds one-off earnings and deductions" do
    r = calc(one_offs: [ { label: "Bonus", kind: "earning", amount: "10000" }, { label: "Canteen", kind: "deduction", amount: "500" } ])
    expect(r.lines.map(&:name)).to include("Bonus", "Canteen")
    expect(r.gross).to eq(106_276)
  end

  it "rejects LOP above the days employed and months outside employment" do
    expect { calc(lop_days: 31) }.to raise_error(Payroll::Error, /exceed/)
    expect { calc(employee: employee.merge(date_of_joining: Date.new(2026, 6, 1))) }.to raise_error(Payroll::Error, /Not employed/)
  end

  it "deducts TDS so the year's total equals the annual tax (mid-year joiner with a revision)" do
    big = Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: 3_000_000, rules:)
    bigger = Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: 3_600_000, rules:)
    joiner = employee.merge(date_of_joining: Date.new(2026, 7, 10))
    ytd = Hash.new(BigDecimal(0)).merge(months: 0)
    total_tds = BigDecimal(0)
    last = nil
    (7..15).each do |m|
      period = Date.new(2026 + (m > 12 ? 1 : 0), ((m - 1) % 12) + 1, 1)
      seg = period >= Date.new(2026, 11, 1) ? bigger : big
      last = calc(period:, employee: joiner, segments: [ { from: Date.new(2026, 7, 10), to: nil, breakdown: seg, compensation_id: 1 } ],
                  ytd: ytd.dup)
      total_tds += last.amount("TDS")
      ytd[:taxable] += last.lines.select { |l| l.earning? && l.taxable }.sum(&:amount)
      ytd[:tds] += last.amount("TDS")
      ytd[:pf_employee] += last.amount("PF_EE")
      ytd[:pt] += last.amount("PT")
      ytd[:months] += 1
    end
    annual = Payroll::Statutory::IncomeTax.call(taxable_income: ytd[:taxable] - 75_000, regime: "new", rules:).total
    expect((total_tds - annual).abs).to be <= 1
  end

  describe "edge cases" do
    it "pays arrears as taxable earnings outside ESI and records them in the snapshot" do
      r = calc(arrears: [ { label: "March arrears", amount: "5000.4" } ])
      arrear = r.line("ARREARS_1")
      expect([ arrear.name, arrear.amount, arrear.taxable, arrear.esi_wage, arrear.display_order ]).to eq([ "March arrears", 5000, true, false, 400 ])
      expect(r.gross).to eq(96_276 + 5000)
      expect(r.snapshot[:arrears]).to eq([ { label: "March arrears", amount: "5000.4" } ])
      expect(r.snapshot[:regular_earnings].keys).to eq(%w[BASIC HRA CONV SPECIAL])
    end

    it "accrues no gratuity when the structure has none" do
      no_gratuity = Payroll::Rules.new(PayrollFixtures.rules_params.merge("gratuity" => { "rate" => 0 }))
      plain = Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: 1_200_000, rules: no_gratuity)
      r = calc(segments: [ { from: Date.new(2026, 4, 1), to: nil, breakdown: plain, compensation_id: 1 } ])
      expect(r.line("GRATUITY")).to be_nil
      expect(r.employer_cost).to eq(r.gross + r.amount("PF_ER"))
    end

    it "refuses deductions above gross pay" do
      expect { calc(one_offs: [ { "label" => "Recovery", "kind" => "deduction", "amount" => 500_000 } ]) }
        .to raise_error(Payroll::Error, /Deductions \(.+\) exceed gross pay/)
    end

    it "prorates a part month on a fixed 30-day basis" do
      rules30 = Payroll::Rules.new(PayrollFixtures.rules_params.deep_merge("proration" => { "basis" => "fixed_30" }))
      r = calc(period: Date.new(2026, 7, 1), rules: rules30, employee: employee.merge(date_of_joining: Date.new(2026, 7, 22)),
               segments: [ { from: Date.new(2026, 7, 22), to: nil, breakdown:, compensation_id: 1 } ])
      expect(r.paid_days).to eq(10) # 10 of 31 July days, out of 30
      expect(r.amount("BASIC")).to eq(13_333)
    end

    it "needs an approved compensation covering the month" do
      expect { calc(segments: []) }.to raise_error(Payroll::Error, "No approved compensation in force during this month")
      leaver = employee.merge(date_of_leaving: Date.new(2026, 4, 10))
      late = [ { from: Date.new(2026, 4, 20), to: nil, breakdown:, compensation_id: 1 } ]
      expect { calc(employee: leaver, segments: late) }.to raise_error(Payroll::Error, /No approved compensation/)
    end

    it "leaves employed days without a compensation unpaid" do
      r = calc(segments: [ { from: Date.new(2026, 4, 16), to: nil, breakdown:, compensation_id: 1 } ])
      expect(r.amount("BASIC")).to eq(20_000)
      expect(r.trace).to include("15 employed day(s) not covered by an approved compensation are unpaid")
    end

    it "pays components that don't prorate on LOP for the days covered" do
      structure = PayrollFixtures.engine_structure
      structure[:components][2][:component] = structure[:components][2][:component].merge(prorate_on_lop: false)
      fixed_conv = Payroll::Breakdown.call(structure:, annual_ctc: 1_200_000, rules:)
      r = calc(lop_days: 10, segments: [ { from: Date.new(2026, 4, 1), to: nil, breakdown: fixed_conv, compensation_id: 1 } ])
      expect(r.amount("CONV")).to eq(1600)
      expect(r.amount("BASIC")).to eq(26_667)
    end

    it "uses the declaration's regime and stops projecting at the leaving month" do
      r = calc(period: Date.new(2026, 6, 1), employee: employee.merge(date_of_leaving: Date.new(2026, 9, 15)),
               declaration: { "regime" => "old" })
      expect(r.snapshot[:tax]).to include(regime: "old", months_remaining: 4)
    end
  end
end
