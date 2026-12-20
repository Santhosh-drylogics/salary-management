require "rails_helper"

RSpec.describe PayrollRuns::ContextLoader do
  include_context "payroll setup"

  let(:employee) { create(:employee, work_state: "KA", date_of_joining: Date.new(2024, 1, 1)) }
  let(:may) { payroll_run!(period: Date.new(2026, 5, 1), status: "computing") }

  def approved_comp(ctc: 1_200_000, from: Date.new(2026, 4, 1), who: employee)
    create(:compensation, :approved, employee: who, annual_ctc: ctc, effective_from: from)
  end

  def load(run = may, ids = [ employee.id ])
    loader = described_class.new(run)
    results = []
    loader.each(ids) { |e, context| results << [ e, context ] }
    results
  end

  def context_for(run = may) = load(run).dig(0, 1)

  describe ".eligible_employees" do
    it "picks India employees employed during the month, keeping inactive leavers until their last month" do
      eligible = [
        create(:employee),
        create(:employee, date_of_joining: Date.new(2026, 5, 31)),
        create(:employee, date_of_leaving: Date.new(2026, 5, 1), active: false)
      ]
      create(:employee, country_code: "US")
      create(:employee, date_of_joining: Date.new(2026, 6, 1))
      create(:employee, date_of_leaving: Date.new(2026, 4, 30))
      create(:employee, active: false)

      expect(described_class.eligible_employees(may)).to match_array(eligible)
    end
  end

  it "exposes the run's statutory rules" do
    expect(described_class.new(may).rules.params).to eq(rule_set.params)
  end

  describe "#each" do
    it "builds a context per employee, in id order, from the approved compensation in force" do
      comp = approved_comp
      create(:compensation, employee:, annual_ctc: 9_000_000, effective_from: Date.new(2026, 5, 10)) # pending
      create(:compensation, :approved, employee:, annual_ctc: 9_000_000, effective_from: Date.new(2026, 6, 1)) # later
      other = create(:employee)
      approved_comp(who: other, ctc: 600_000)

      results = load(may, [ other.id, employee.id ])
      expect(results.map(&:first)).to eq([ employee, other ])
      context = results.dig(0, 1)
      expect(context).to be_a(Payroll::Calculator::Context)
      expect(context.period).to eq(Date.new(2026, 5, 1))
      expect(context.employee).to include(id: employee.id, code: employee.employee_code, work_state: "KA")
      expect(context.segments.size).to eq(1)
      expect(context.segments.first).to include(from: Date.new(2026, 5, 1), to: Date.new(2026, 5, 31), compensation_id: comp.id)
      expect(context.segments.first[:breakdown].monthly_gross).to eq(96_276)
      expect(context).to have_attributes(lop_days: 0, one_offs: [], arrears: [], declaration: nil, ytd: {},
                                         esi_period_start_gross: 96_276)
      expect(context.statutory_components["pf_employee"]).to include(code: "PF_EE")
      expect(context.rules).to be_a(Payroll::Rules)
    end

    it "splits the month into segments at a mid-month revision" do
      first = approved_comp
      second = approved_comp(ctc: 1_500_000, from: Date.new(2026, 5, 16))

      segments = context_for.segments
      expect(segments.map { |s| s.slice(:from, :to, :compensation_id) }).to eq([
        { from: Date.new(2026, 5, 1), to: Date.new(2026, 5, 15), compensation_id: first.id },
        { from: Date.new(2026, 5, 16), to: Date.new(2026, 5, 31), compensation_id: second.id }
      ])
    end

    it "starts with a revision that begins mid-month when nothing was in force before it" do
      comp = approved_comp(from: Date.new(2026, 5, 10))
      employee.update!(date_of_joining: Date.new(2026, 5, 10))
      context = context_for
      expect(context.segments.map { |s| s.slice(:from, :compensation_id) })
        .to eq([ { from: Date.new(2026, 5, 10), compensation_id: comp.id } ])
      expect(context.esi_period_start_gross).to eq(96_276) # gross at joining
    end

    it "uses the run's inputs and the FY's tax declaration" do
      approved_comp
      may.payroll_inputs.create!(employee:, lop_days: 2,
                                 items: [ { "label" => "Bonus", "kind" => "earning", "amount" => "5000", "taxable" => false } ])
      TaxDeclaration.create!(employee:, financial_year: "2026-27", regime: "old", monthly_rent: 20_000, metro_city: true,
                             items: { "80C" => "150000" })
      TaxDeclaration.create!(employee:, financial_year: "2025-26", regime: "new")

      context = context_for
      expect(context.lop_days).to eq(2)
      expect(context.one_offs).to eq([ { label: "Bonus", kind: "earning", amount: BigDecimal("5000"), taxable: false } ])
      expect(context.declaration).to eq(regime: "old", items: { "80C" => BigDecimal("150000") }, monthly_rent: 20_000,
                                        metro_city: true)
    end

    it "yields a Payroll::Error for an employee without an approved compensation, and carries on" do
      create(:compensation, employee:, effective_from: Date.new(2026, 4, 1)) # pending only
      other = create(:employee)
      approved_comp(who: other)

      results = load(may, [ employee.id, other.id ])
      expect(results.dig(0, 1)).to be_a(Payroll::Error)
      expect(results.dig(0, 1).message).to eq("No approved compensation in force for May 2026")
      expect(results.dig(1, 1)).to be_a(Payroll::Calculator::Context)
    end

    it "yields a Payroll::Error for a compensation without a salary structure" do
      approved_comp.update_column(:salary_structure_id, nil)
      expect(context_for.message).to eq("Compensation from 2026-04-01 has no salary structure")
    end

    it "uses no ESI start gross when the compensation at the contribution period's start can't be broken down" do
      approved_comp.update_column(:salary_structure_id, nil)
      approved_comp(from: Date.new(2026, 5, 1))
      expect(context_for.esi_period_start_gross).to be_nil
    end

    it "uses no ESI start gross when nothing was in force at the contribution period's start" do
      approved_comp(from: Date.new(2026, 5, 1))
      expect(context_for.esi_period_start_gross).to be_nil
    end

    it "breaks each compensation down once per PF choice" do
      approved_comp
      expect(Payroll::Breakdown).to receive(:call).once.and_call_original
      expect(context_for.segments.first[:breakdown]).to be_present
    end

    it "honours the employee's PF opt-out in the breakdown" do
      approved_comp
      employee.update!(pf_opted_out: true)
      codes = context_for.segments.first[:breakdown].employer_contributions.map(&:code)
      expect(codes).not_to include("PF_ER")
    end
  end

  describe "year-to-date figures" do
    let(:april) { payroll_run!(period: Date.new(2026, 4, 1), status: "computed") }

    let!(:comp) { approved_comp }

    # The month paid the compensation in force, so it yields no arrears.
    def april_entry!(run = april, codes: {})
      payroll_entry!(run, employee, snapshot: { "compensations" => [ { "compensation_id" => comp.id } ] }, lines: [
        line_item("BASIC", "Basic", "earning", 40_000).merge(taxable: true),
        line_item("HRA", "HRA", "earning", 20_000).merge(taxable: true),
        line_item("REIMB", "Reimbursement", "earning", 500),
        line_item(codes.fetch(:tds, "TDS"), "Income tax", "deduction", 1_000),
        line_item("PF_EE", "PF", "deduction", 1_800),
        line_item("PT", "PT", "deduction", 200)
      ])
    end

    it "sums approved runs earlier in the financial year" do
      april_entry!
      approve_run!(april)
      march = payroll_run!(period: Date.new(2026, 3, 1), status: "computed") # previous FY
      payroll_entry!(march, employee, snapshot: { "compensations" => [ { "compensation_id" => comp.id } ] }, lines: [ line_item("BASIC", "Basic", "earning", 99_999).merge(taxable: true) ])
      approve_run!(march)

      expect(context_for.ytd).to eq(taxable: 60_000, tds: 1_000, pf_employee: 1_800, pt: 200, salary_for_hra: 40_000,
                                    hra: 20_000, months: 1)
    end

    it "ignores runs that are not approved" do
      april_entry!
      expect(context_for.ytd).to eq({})
    end

    it "falls back to the default component codes when a statutory component isn't configured" do
      allow(PayrollSettings).to receive(:statutory_components)
        .and_return("tds" => { code: "INCOME_TAX", name: "Income tax", display_order: 530 })
      april_entry!(codes: { tds: "INCOME_TAX" })
      approve_run!(april)

      expect(context_for.ytd).to include(tds: 1_000, pf_employee: 1_800, pt: 200)
    end

    it "counts no salary for HRA when the rules list no salary components" do
      params = PayrollFixtures.rules_params.deep_dup
      params["income_tax"]["hra"]["salary_components"] = []
      draft = create(:statutory_rule_set, version: 99, params:)
      april_entry!
      approve_run!(april)

      expect(context_for(payroll_run!(period: Date.new(2026, 5, 1), rule_set: draft)).ytd)
        .to include(salary_for_hra: 0, hra: 20_000)
    end
  end

  describe "arrears for back-dated revisions" do
    let(:april) { payroll_run!(period: Date.new(2026, 4, 1), status: "computed") }
    let!(:old_comp) { approved_comp(ctc: 1_000_000) }

    def paid_entry!(run, comp_ids, earnings, ratio: "1", arrears: [])
      payroll_entry!(run, employee, snapshot: { "compensations" => comp_ids.map { |id| { "compensation_id" => id } },
                                                "paid_ratio" => ratio, "regular_earnings" => earnings, "arrears" => arrears })
    end

    it "pays the difference for a locked month when a revision was approved later" do
      entry = paid_entry!(april, [ old_comp.id ], { "BASIC" => "50000", "SPECIAL" => "30000" })
      approve_run!(april)
      revision = approved_comp(ctc: 1_200_000)

      expect(context_for.arrears).to eq([
        { label: "Arrears – Apr 2026", amount: BigDecimal("16276"), entry_id: entry.id, compensation_id: revision.id }
      ])
    end

    it "scales what was due by the month's paid ratio" do
      paid_entry!(april, [ old_comp.id ], { "BASIC" => "40000" }, ratio: "0.5")
      approve_run!(april)
      approved_comp(ctc: 1_200_000)

      expect(context_for.arrears.first[:amount]).to eq(BigDecimal("8138"))
    end

    it "pays nothing when the month already paid the compensation in force" do
      paid_entry!(april, [ old_comp.id ], { "BASIC" => "1" })
      approve_run!(april)
      expect(context_for.arrears).to eq([])
    end

    it "pays nothing for a difference under one rupee" do
      paid_entry!(april, [ old_comp.id ], { "BASIC" => "96275.5" })
      approve_run!(april)
      approved_comp(ctc: 1_200_000)
      expect(context_for.arrears).to eq([])
    end

    it "settles each month and compensation once" do
      entry = paid_entry!(april, [ old_comp.id ], { "BASIC" => "80000" })
      approve_run!(april)
      revision = approved_comp(ctc: 1_200_000)
      paid_entry!(may, [ revision.id ], { "BASIC" => "96276" },
                  arrears: [ { "entry_id" => entry.id, "compensation_id" => revision.id } ])
      may.update!(status: "computed")
      approve_run!(may)

      june = payroll_run!(period: Date.new(2026, 6, 1), status: "computing")
      expect(context_for(june).arrears).to eq([])
    end

    it "skips months before any compensation was in force, and unapproved months" do
      old_comp.update_column(:effective_from, Date.new(2026, 5, 1))
      paid_entry!(april, [], { "BASIC" => "1" })
      approve_run!(april)
      expect(context_for.arrears).to eq([])

      unapproved = payroll_run!(period: Date.new(2026, 3, 1), status: "computed")
      paid_entry!(unapproved, [], { "BASIC" => "1" })
      expect(context_for.arrears).to eq([])
    end
  end
end
