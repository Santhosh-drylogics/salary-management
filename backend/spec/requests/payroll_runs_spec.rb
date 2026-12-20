require "rails_helper"

RSpec.describe "Payroll runs" do
  include ActiveJob::TestHelper
  include_context "org fixture"
  include_context "payroll setup"

  let(:hr_admin) { create(:user, :hr_admin) }
  let(:finance) { create(:user, :finance_manager) }
  let(:dept_head) { create(:user, :department_head, departments: [ eng ]) }

  before do
    [ eng_in, fin_in ].each do |e|
      e.update!(work_state: "KA", date_of_joining: Date.new(2024, 1, 1))
      create(:compensation, :approved, employee: e, annual_ctc: 1_200_000)
    end
  end

  def create_run(period = "2026-04", user: hr_admin)
    post "/api/v1/payroll_runs", params: { period: }, headers: auth_headers(user)
  end

  def compute(run_id, user: hr_admin)
    perform_enqueued_jobs { post "/api/v1/payroll_runs/#{run_id}/compute", headers: auth_headers(user) }
  end

  it "runs the full lifecycle: create → compute → approve (maker ≠ checker) → locked" do
    create_run
    expect(response).to have_http_status(:created)
    id = json["id"]

    compute(id)
    expect(response).to have_http_status(:accepted)
    run = PayrollRun.find(id)
    expect(run).to be_computed
    expect(run.computed_count).to eq(2) # India employees only
    expect(run.error_count).to eq(0)
    expect(BigDecimal(run.totals["gross"])).to eq(2 * 96_276)

    post "/api/v1/payroll_runs/#{id}/approve", headers: auth_headers(hr_admin)
    expect(response).to have_http_status(:forbidden) # HR Admin lacks payroll.approve

    preparer = create(:user, :super_admin)
    compute(id, user: preparer)
    post "/api/v1/payroll_runs/#{id}/approve", headers: auth_headers(preparer)
    expect(response).to have_http_status(:forbidden) # self-approval

    post "/api/v1/payroll_runs/#{id}/approve", headers: auth_headers(finance)
    expect(response).to have_http_status(:ok)
    expect(run.reload).to be_approved
    expect(AuditLog.where(resource_type: "PayrollRun", resource_id: id).pluck(:action))
      .to include("payroll_run.create", "payroll_run.compute", "payroll_run.approve")

    compute(id)
    expect(response).to have_http_status(:forbidden)
    expect { PayrollEntry.connection.execute("UPDATE payroll_entries SET net_pay = 1 WHERE payroll_run_id = #{id}") }
      .to raise_error(ActiveRecord::StatementInvalid, /locked/)
  end

  it "only organization-wide users with payroll.prepare can create runs" do
    create_run(user: create(:user, :hr_manager, countries: [ "IN" ]))
    expect(response).to have_http_status(:forbidden)
  end

  it "requires runs in order and an approved previous month" do
    create_run("2026-04")
    create_run("2026-05")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json["error"]).to match(/Approve the April 2026 run first/)
  end

  it "records per-employee errors without failing the run, and blocks approval" do
    fin_in.compensations.update_all(salary_structure_id: nil)
    create_run
    compute(json["id"])
    run = PayrollRun.last
    expect(run).to be_computed
    expect(run.error_count).to eq(1)
    post "/api/v1/payroll_runs/#{run.id}/approve", headers: auth_headers(finance)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json["error"]).to match(/have errors/)
  end

  it "gives identical results on recompute" do
    create_run
    id = json["id"]
    compute(id)
    first = PayrollEntry.where(payroll_run_id: id).order(:employee_id).map { |e| [ e.employee_id, e.net_pay, e.payroll_line_items.map { [ _1.component_code, _1.amount ] } ] }
    compute(id)
    second = PayrollEntry.where(payroll_run_id: id).order(:employee_id).map { |e| [ e.employee_id, e.net_pay, e.payroll_line_items.map { [ _1.component_code, _1.amount ] } ] }
    expect(second).to eq(first)
  end

  describe "inputs" do
    it "lets scoped HR enter LOP for their employees, marks the run for recompute, and 404s outside scope" do
      hr_exec = create(:user, :hr_executive, departments: [ eng ])
      create_run
      id = json["id"]
      compute(id)

      get "/api/v1/payroll_runs/#{id}/inputs", headers: auth_headers(hr_exec)
      expect(json["data"].map { _1["employee"]["id"] }).to eq([ eng_in.id ])

      put "/api/v1/payroll_runs/#{id}/inputs/#{eng_in.id}", params: { payroll_input: { lop_days: 2 } }, headers: auth_headers(hr_exec)
      expect(response).to have_http_status(:ok), response.body
      expect(PayrollRun.find(id).needs_recompute).to be true

      put "/api/v1/payroll_runs/#{id}/inputs/#{fin_in.id}", params: { payroll_input: { lop_days: 2 } }, headers: auth_headers(hr_exec)
      expect(response).to have_http_status(:not_found)

      post "/api/v1/payroll_runs/#{id}/approve", headers: auth_headers(finance)
      expect(response).to have_http_status(:unprocessable_content) # needs recompute

      compute(id)
      expect(PayrollEntry.find_by(payroll_run_id: id, employee: eng_in).paid_days).to eq(28)
    end

    it "refuses input changes on a locked run" do
      create_run
      id = json["id"]
      compute(id)
      post "/api/v1/payroll_runs/#{id}/approve", headers: auth_headers(finance)
      put "/api/v1/payroll_runs/#{id}/inputs/#{eng_in.id}", params: { payroll_input: { lop_days: 1 } }, headers: auth_headers(hr_admin)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "scoped viewing" do
    before do
      create_run
      compute(json["id"])
    end

    let(:run) { PayrollRun.last }

    it "shows a department head only their department's entries and no org-wide totals" do
      get "/api/v1/payroll_runs/#{run.id}", headers: auth_headers(dept_head)
      expect(json["totals"]).to be_nil
      get "/api/v1/payroll_runs/#{run.id}/entries", headers: auth_headers(dept_head)
      expect(json["data"].map { _1["employee"]["id"] }).to eq([ eng_in.id ])
      get "/api/v1/payroll_runs/#{run.id}/summary", headers: auth_headers(dept_head)
      expect(json["totals"]["employees"]).to eq(1)
      other = run.payroll_entries.find_by(employee: fin_in)
      get "/api/v1/payroll_entries/#{other.id}", headers: auth_headers(dept_head)
      expect(response).to have_http_status(:not_found)
    end

    it "explains an entry with a calculation trace" do
      entry = run.payroll_entries.find_by(employee: eng_in)
      get "/api/v1/payroll_entries/#{entry.id}", headers: auth_headers(finance)
      expect(json["lines"].map { _1["code"] }).to include("BASIC", "PF_EE", "PF_ER")
      expect(json["trace"].join).to include("Net pay")
    end

    it "serves payslips only for approved runs" do
      entry = run.payroll_entries.find_by(employee: eng_in)
      get "/api/v1/payroll_entries/#{entry.id}/payslip", headers: auth_headers(finance)
      expect(response).to have_http_status(:forbidden)
      post "/api/v1/payroll_runs/#{run.id}/approve", headers: auth_headers(finance)
      get "/api/v1/payroll_entries/#{entry.id}/payslip", headers: auth_headers(finance)
      expect(response.media_type).to eq("application/pdf")
      text = PDF::Reader.new(StringIO.new(response.body)).pages.map(&:text).join
      expect(text).to include("Payslip", "Net pay", eng_in.employee_code)
    end
  end

  describe "arrears and YTD" do
    it "pays a back-dated revision as arrears in the next run and feeds YTD into TDS" do
      create_run("2026-04")
      compute(json["id"])
      post "/api/v1/payroll_runs/#{PayrollRun.last.id}/approve", headers: auth_headers(finance)
      create_run("2026-05")
      compute(json["id"])
      post "/api/v1/payroll_runs/#{PayrollRun.last.id}/approve", headers: auth_headers(finance)

      # Raise approved in June, effective from April.
      create(:compensation, :approved, employee: eng_in, annual_ctc: 1_440_000, effective_from: Date.new(2026, 4, 1))
      create_run("2026-06")
      compute(json["id"])
      entry = PayrollRun.last.payroll_entries.find_by(employee: eng_in)
      arrears = entry.payroll_line_items.select { _1.component_code.start_with?("ARREARS_") }
      monthly_diff = Payroll::Breakdown.call(structure: structure.as_engine_data, annual_ctc: 1_440_000, rules: PayrollFixtures.rules)
                                       .earnings.sum { |l| (l.amount / 12).round } - 96_276
      expect(arrears.size).to eq(2)
      expect(arrears.sum(&:amount)).to eq(2 * monthly_diff)
      expect(entry.snapshot.dig("tax", "tds_so_far").to_d).to eq(
        PayrollLineItem.joins(payroll_entry: :payroll_run).where(component_code: "TDS", payroll_entries: { employee_id: eng_in.id })
                       .where(payroll_runs: { status: "approved" }).sum(:amount)
      )

      # Approved arrears are not paid twice.
      post "/api/v1/payroll_runs/#{PayrollRun.last.id}/approve", headers: auth_headers(finance)
      create_run("2026-07")
      compute(json["id"])
      july = PayrollRun.last.payroll_entries.find_by(employee: eng_in)
      expect(july.payroll_line_items.map(&:component_code).grep(/ARREARS/)).to be_empty
    end
  end
end
