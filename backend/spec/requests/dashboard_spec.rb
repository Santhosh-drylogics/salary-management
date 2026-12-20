require "rails_helper"

RSpec.describe "Dashboard" do
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers
  include_context "org fixture"
  include_context "payroll setup"

  let(:hr_admin) { create(:user, :hr_admin) }
  let(:finance) { create(:user, :finance_manager) }
  let(:dept_head) { create(:user, :department_head, departments: [ eng ]) }

  around { |example| travel_to(Time.zone.local(2026, 4, 20, 10)) { example.run } }

  before do
    [ eng_in, fin_in ].each_with_index do |e, i|
      e.update!(work_state: "KA", date_of_joining: Date.new(2024, 1, 1), pan: "ABCDE123#{i}F", uan: "10000000000#{i}",
                bank_account_number: "12345678901#{i}", ifsc: "HDFC0001234")
      create(:compensation, :approved, employee: e, annual_ctc: 1_200_000, effective_from: Date.new(2026, 4, 1))
    end
    post "/api/v1/payroll_runs", params: { period: "2026-04" }, headers: auth_headers(hr_admin)
    @run_id = json["id"]
    perform_enqueued_jobs { post "/api/v1/payroll_runs/#{@run_id}/compute", headers: auth_headers(hr_admin) }
  end

  def dashboard(user)
    get "/api/v1/dashboard", headers: auth_headers(user)
    expect(response).to have_http_status(:ok)
    json
  end

  it "shows the current pay run with org-wide totals and statutory dues" do
    body = dashboard(hr_admin)
    pay_run = body["pay_run"]
    expect(pay_run["run"]).to include("id" => @run_id, "status" => "computed", "pay_date" => "2026-04-30")
    expect(pay_run["run"]["can"]).to eq("compute" => true, "approve" => false)
    expect(pay_run["totals"]["employees"]).to eq(2)
    expect(pay_run["next_period"]).to be_nil # April isn't approved yet

    april = body["cost_trend"]["months"].first
    expect(body["cost_trend"]["months"].size).to eq(12)
    expect(april).to include("run_id" => @run_id, "employees" => 2)
    expect(BigDecimal(april["statutory"]["PF_EE"])).to eq(2 * 1800)
    stack = %w[net_pay taxes employee_statutory other_deductions employer_contributions].sum { |k| BigDecimal(april[k]) }
    expect(stack).to eq(BigDecimal(april["employer_cost"])) # the chart's stack adds up to the payroll cost
  end

  it "gives Finance the approval to-do, and HR the next month once approved" do
    expect(dashboard(hr_admin)["todos"].map { |t| t["key"] }).not_to include("approve_runs") # preparer can't approve
    todo = dashboard(finance)["todos"].find { |t| t["key"] == "approve_runs" }
    expect(todo).to include("count" => 1, "items" => [ { "label" => "April 2026", "link" => "/payroll/#{@run_id}" } ])
    expect(dashboard(finance)["pay_run"]["run"]["can"]["approve"]).to be(true)

    post "/api/v1/payroll_runs/#{@run_id}/approve", headers: auth_headers(finance)
    expect(dashboard(hr_admin)["pay_run"]["next_period"]).to eq("2026-05-01")
    expect(dashboard(finance)["pay_run"]["next_period"]).to be_nil # Finance doesn't prepare runs
    expect(dashboard(finance)["todos"].map { |t| t["key"] }).not_to include("approve_runs")
  end

  it "limits every figure to a scoped user's employees" do
    body = dashboard(dept_head)
    expect(body["pay_run"]["totals"]["employees"]).to eq(1) # only eng_in
    expect(body["cost_trend"]["months"].first["employees"]).to eq(1)
    expect(body["headcount"]).to eq(Employee.where(department: eng, active: true).count)
    expect(body).not_to have_key("pending_approvals")
  end

  it "flags missing statutory details and an unverified rule set to the people who can fix them" do
    eng_in.update!(uan: nil)
    rule_set.update_column(:params, rule_set.params.merge("unverified" => true))
    keys = dashboard(hr_admin)["todos"].map { |t| t["key"] }
    expect(keys).to include("statutory_details", "rule_set_unverified")
    expect(dashboard(dept_head)["todos"]).to eq([])
  end
end
