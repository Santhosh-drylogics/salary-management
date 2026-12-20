require "rails_helper"

RSpec.describe DashboardOverview do
  let(:today) { Date.new(2026, 6, 15) }
  let!(:eng) { create(:department, name: "Engineering") }
  let!(:fin) { create(:department, name: "Finance") }
  let(:admin) { create(:user, :super_admin) }
  let(:preparer) { create(:user, :hr_admin) }
  let!(:rule_set) { PayrollFixtures.rule_set! }

  def overview(user = admin, at: today) = described_class.new(user, today: at).as_json

  # An employee with every statutory detail filled in (each with its own PAN), unless overridden.
  def employee(dept = eng, **attrs)
    @pans = (@pans || 0) + 1
    complete = { work_state: "KA", uan: "123456789012", pan: format("ABCDE%04dF", @pans), bank_account_number: "12345678" }
    create(:employee, department: dept, first_name: "Emp", date_of_joining: Date.new(2025, 1, 1), **complete, **attrs)
  end

  def run(period, status: "computed", prepared_by: preparer, **attrs)
    PayrollRun.create!(period:, status:, statutory_rule_set: rule_set, prepared_by:, **attrs)
  end

  def entry(run, employee, status: "ok", gross: 0, deductions: 0, net: 0, cost: 0, lines: {})
    PayrollEntry.create!(payroll_run: run, employee:, status:, gross:, total_deductions: deductions, net_pay: net,
                         employer_cost: cost).tap do |e|
      lines.each { |code, amount| PayrollLineItem.create!(payroll_entry: e, component_code: code, name: code, kind: "deduction", amount:) }
    end
  end

  describe "headcount and employee figures" do
    it "counts active employees by department, country and statutory readiness" do
      employee(eng, country_code: "IN", date_of_joining: Date.new(2026, 6, 1))
      employee(eng, country_code: "IN", pan: nil, employee_code: "B1", last_name: "Missing")
      employee(fin, country_code: "US", date_of_leaving: Date.new(2026, 6, 30), work_state: nil)
      employee(fin, country_code: "IN", active: false)

      body = overview
      expect(body).to include(today:, headcount: 3, by_department: { "Engineering" => 2, "Finance" => 1 }, by_country: { "IN" => 2, "US" => 1 })
      expect(body[:employees]).to eq(active: 3, india: 2, joined_this_month: 1, leaving_this_month: 1, missing_statutory_details: 1)
    end

    it "only counts the viewer's scope and leaves out sections they can't see" do
      employee(eng)
      employee(fin)
      head = create(:user, :department_head, departments: [ eng ])

      body = overview(head)
      expect(body).to include(headcount: 1, by_department: { "Engineering" => 1 })
      expect(body.keys).to contain_exactly(:today, :headcount, :by_department, :by_country, :employees, :payroll, :latest_run,
                                           :pay_run, :cost_trend, :todos)
      expect(body[:todos]).to eq([])
    end

    it "shows nothing but the empty frame to a user without permissions" do
      employee(eng)
      body = overview(create(:user))
      expect(body).to eq(today:, headcount: 0, by_department: {}, by_country: {},
                         employees: { active: 0, india: 0, joined_this_month: 0, leaving_this_month: 0, missing_statutory_details: 0 },
                         todos: [])
    end
  end

  describe "payroll (annual CTC)" do
    it "sums each active employee's latest approved CTC in force, by currency" do
      a = employee(eng)
      b = employee(fin, country_code: "US", pan: nil, work_state: nil)
      gone = employee(eng, active: false)
      create(:compensation, :approved, employee: a, annual_ctc: 1_000_000, effective_from: Date.new(2025, 4, 1))
      create(:compensation, :approved, employee: a, annual_ctc: 1_200_000, effective_from: Date.new(2026, 4, 1))
      create(:compensation, :approved, employee: a, annual_ctc: 9_000_000, effective_from: Date.new(2026, 7, 1))
      create(:compensation, employee: a, annual_ctc: 5_000_000, effective_from: Date.new(2026, 5, 1))
      create(:compensation, :approved, employee: b, annual_ctc: 100_000, effective_from: Date.new(2026, 1, 1))
      create(:compensation, :approved, employee: gone, annual_ctc: 700_000, effective_from: Date.new(2026, 1, 1))

      expect(overview[:payroll]).to eq("INR" => "1200000.0", "USD" => "100000.0")
    end
  end

  describe "pending approvals" do
    it "counts pending proposals the viewer can approve, excluding their own" do
      a = employee(eng)
      create(:compensation, employee: a)
      create(:compensation, employee: a, effective_from: Date.new(2026, 5, 1))
      create(:compensation, employee: a, created_by: admin)
      create(:compensation, :approved, employee: a)

      body = overview
      expect(body[:pending_approvals]).to eq(2)
      todo = body[:todos].find { it[:key] == "compensations" }
      expect(todo).to include(label: "Salary revisions waiting for your approval", count: 2, severity: "warning")
      expect(todo[:items]).to eq([
        { label: "#{a.full_name} · from 1 Apr 2026", link: "/employees/#{a.id}?tab=compensation" },
        { label: "#{a.full_name} · from 1 May 2026", link: "/employees/#{a.id}?tab=compensation" }
      ])
    end

    it "is left out for a viewer without salaries.approve" do
      expect(overview(create(:user, :hr_executive))).not_to include(:pending_approvals)
    end
  end

  describe "pay run" do
    it "has no run and offers the current month to a preparer when nothing has run yet" do
      body = overview(preparer)
      expect(body[:latest_run]).to be_nil
      expect(body[:pay_run]).to eq(run: nil, next_period: Date.new(2026, 6, 1))
    end

    it "offers no next period to a viewer who can't prepare payroll" do
      expect(overview(create(:user, :finance_manager))[:pay_run]).to eq(run: nil, next_period: nil)
    end

    it "offers the month after an approved run" do
      run(Date.new(2026, 5, 1)).update!(status: "approved", approved_by: admin)
      expect(overview(preparer)[:pay_run][:next_period]).to eq(Date.new(2026, 6, 1))
    end

    it "summarizes the latest run with totals over the viewer's employees and what they may do" do
      run(Date.new(2026, 4, 1), status: "draft")
      latest = run(Date.new(2026, 5, 1), needs_recompute: true, total_employees: 3, computed_count: 2, error_count: 1)
      a = employee(eng)
      b = employee(eng)
      c = employee(fin)
      entry(latest, a, gross: 100, deductions: 10, net: 90, cost: 110)
      entry(latest, b, gross: 200, deductions: 20, net: 180, cost: 220)
      entry(latest, c, status: "error")

      head = create(:user, :department_head, departments: [ eng ])
      body = overview(admin)
      expect(body[:latest_run]).to eq(id: latest.id, label: "May 2026", status: "computed", needs_recompute: true)
      expect(body[:pay_run]).to eq(
        run: { id: latest.id, label: "May 2026", period: Date.new(2026, 5, 1), status: "computed", needs_recompute: true,
               pay_date: Date.new(2026, 5, 31), unverified: true, progress: { total: 3, computed: 2, errors: 1 },
               can: { compute: true, approve: true } },
        totals: { employees: 2, errors: 1, gross: "300.0", deductions: "30.0", net_pay: "270.0", employer_cost: "330.0" },
        next_period: nil
      )
      expect(overview(head)[:pay_run]).to include(totals: hash_including(employees: 2, errors: 0),
                                                  run: hash_including(can: { compute: false, approve: false }))
    end
  end

  describe "cost trend" do
    it "splits each month of the financial year into take-home, taxes, statutory and employer contributions" do
      april = run(Date.new(2026, 4, 1))
      may = run(Date.new(2026, 5, 1))
      run(Date.new(2025, 4, 1)) # previous year: ignored
      a = employee(eng)
      b = employee(eng)
      entry(april, a, gross: 100_000, deductions: 15_000, net: 85_000, cost: 110_000,
                      lines: { "TDS" => 8000, "PT" => 200, "PF_EE" => 1800, "PF_ER" => 1800, "BONUS" => 50 })
      entry(april, b, status: "error", gross: 999)

      trend = overview[:cost_trend]
      expect(trend[:financial_year]).to eq("2026-27")
      expect(trend[:months].map { it[:label] }).to eq(%w[Apr May Jun Jul Aug Sep Oct Nov Dec Jan Feb Mar])
      expect(trend[:months][0]).to eq(
        period: Date.new(2026, 4, 1), label: "Apr", run_id: april.id, status: "computed", employees: 1,
        gross: "100000.0", net_pay: "85000.0", employer_cost: "110000.0", taxes: "8200.0", employee_statutory: "1800.0",
        other_deductions: "5000.0", employer_contributions: "10000.0",
        statutory: { "PF_EE" => "1800.0", "PF_ER" => "1800.0", "ESI_EE" => "0", "ESI_ER" => "0", "PT" => "200.0", "TDS" => "8000.0" }
      )
      expect(trend[:months][1]).to eq(period: Date.new(2026, 5, 1), label: "May", run_id: may.id, status: "computed", employees: 0)
      expect(trend[:months][2]).to eq(period: Date.new(2026, 6, 1), label: "Jun", run_id: nil, status: nil, employees: 0)
    end
  end

  describe "to-dos" do
    def todo(body, key) = body[:todos].find { it[:key] == key }
    def keys(body) = body[:todos].map { it[:key] }

    it "lists computed runs the viewer may approve (not ones they prepared)" do
      own = run(Date.new(2026, 4, 1), prepared_by: admin)
      other = run(Date.new(2026, 5, 1))
      body = overview
      expect(todo(body, "approve_runs")).to eq(key: "approve_runs", label: "Payroll runs waiting for your approval", count: 1,
                                               severity: "warning", items: [ { label: "May 2026", link: "/payroll/#{other.id}" } ])
      expect(own).to be_persisted
    end

    it "asks to recompute a stale or failed latest run and to review entry errors" do
      latest = run(Date.new(2026, 5, 1), needs_recompute: true)
      entry(latest, employee(eng), status: "error")
      body = overview(preparer)
      expect(todo(body, "recompute")).to eq(key: "recompute", label: "May 2026 needs to be computed again", count: 1, severity: "error",
                                            items: [ { label: "May 2026", link: "/payroll/#{latest.id}" } ])
      expect(todo(body, "entry_errors")).to include(label: "Employees with calculation errors in May 2026", count: 1, severity: "error")

      latest.update!(needs_recompute: false, status: "failed")
      expect(keys(overview(preparer))).to include("recompute")
    end

    it "has no run to-dos for a healthy latest run" do
      run(Date.new(2026, 5, 1))
      expect(keys(overview(preparer))).to exclude("recompute", "entry_errors", "approve_runs")
    end

    it "lists India employees missing statutory details, at most five" do
      6.times { |i| employee(eng, pan: nil, employee_code: "M#{i}", last_name: "L#{i}") }
      employee(eng, country_code: "US", pan: nil)
      item = todo(overview(preparer), "statutory_details")
      expect(item).to include(count: 6, severity: "info", label: "India employees missing PAN, UAN, bank, state or joining date")
      expect(item[:items].size).to eq(5)
      expect(item[:items].first).to eq(label: "Emp L0 (M0)", link: "/employees/#{Employee.find_by!(employee_code: 'M0').id}?tab=statutory")
    end

    it "lists active employees without an approved salary" do
      paid = employee(eng)
      unpaid = employee(eng, employee_code: "U1")
      create(:compensation, :approved, employee: paid)
      create(:compensation, employee: unpaid)
      expect(todo(overview(preparer), "no_compensation")).to include(
        count: 1, items: [ { label: "#{unpaid.full_name} (U1)", link: "/employees/#{unpaid.id}?tab=compensation" } ]
      )
    end

    it "lists old-regime India employees without this year's declaration" do
      declared = employee(eng, tax_regime: "old")
      undeclared = employee(eng, tax_regime: "old", employee_code: "O1")
      employee(eng, tax_regime: "new")
      TaxDeclaration.create!(employee: declared, financial_year: "2026-27", regime: "old")
      TaxDeclaration.create!(employee: undeclared, financial_year: "2025-26", regime: "old")
      expect(todo(overview(preparer), "declarations")).to include(
        label: "Old-regime employees without FY 2026-27 tax declarations", count: 1,
        items: [ { label: "#{undeclared.full_name} (O1)", link: "/employees/#{undeclared.id}?tab=tax" } ]
      )
    end

    it "flags an unverified rule set for the year" do
      expect(todo(overview(preparer), "rule_set_unverified")).to eq(
        key: "rule_set_unverified", label: "FY 2026-27 statutory values not yet signed off by Finance", count: 1, severity: "warning",
        items: [ { label: "Review rule set", link: "/statutory/#{rule_set.id}" } ]
      )
    end

    it "flags a missing rule set for the year" do
      expect(todo(overview(preparer, at: Date.new(2027, 5, 1)), "rule_set_missing")).to include(
        label: "No active statutory rule set for FY 2027-28", severity: "error", items: [ { label: "Statutory rules", link: "/statutory" } ]
      )
    end

    it "has no rule set to-do once the values are signed off" do
      rule_set.update_columns(params: rule_set.params.merge("unverified" => false))
      expect(keys(overview(preparer))).to exclude("rule_set_missing", "rule_set_unverified")
    end

    it "leaves out to-dos with nothing to do" do
      employee(eng).tap { create(:compensation, :approved, employee: it) }
      rule_set.update_columns(params: rule_set.params.merge("unverified" => false))
      expect(overview(preparer)[:todos]).to eq([])
    end
  end
end
