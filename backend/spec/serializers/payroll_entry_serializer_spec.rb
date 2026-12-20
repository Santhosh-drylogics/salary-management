require "rails_helper"

RSpec.describe PayrollEntrySerializer do
  let(:department) { build_stubbed(:department, name: "Engineering") }
  let(:employee) { stub_employee(department:, employee_code: "E00007", first_name: "Ravi", last_name: "Kumar") }
  let(:snapshot) do
    { "paid_ratio" => "1.0", "compensations" => [], "pf" => { "employee" => "1800" }, "esi" => nil, "tax" => {},
      "arrears" => [], "rules_unverified" => false, "rule_set_version" => 2, "employee" => { "code" => "E00007" } }
  end
  let(:entry) do
    PayrollEntry.new(id: 9, payroll_run_id: 3, employee:, status: "ok", error: nil, paid_days: BigDecimal("30"),
                     lop_days: BigDecimal("0"), gross: BigDecimal("50000"), total_deductions: BigDecimal("2000.5"),
                     net_pay: BigDecimal("47999.5"), employer_cost: BigDecimal("53600"), snapshot:,
                     trace: [ { "step" => "gross" } ])
  end

  it "serializes the summary with amounts as strings" do
    expect(described_class.new(entry).as_json).to eq(
      id: 9, payroll_run_id: 3, status: "ok", error: nil,
      employee: { id: employee.id, employee_code: "E00007", full_name: "Ravi Kumar", department: "Engineering" },
      paid_days: "30.0", lop_days: "0.0", gross: "50000.0", total_deductions: "2000.5", net_pay: "47999.5",
      employer_cost: "53600.0"
    )
  end

  it "adds line items, trace and a whitelisted snapshot in detail" do
    line = PayrollLineItem.new(component_code: "BASIC", name: "Basic", kind: "earning", amount: BigDecimal("20000"),
                               taxable: true)
    allow(entry).to receive(:payroll_line_items).and_return([ line ])

    json = described_class.new(entry, detail: true).as_json
    expect(json[:lines]).to eq([ { code: "BASIC", name: "Basic", kind: "earning", amount: "20000.0", taxable: true } ])
    expect(json[:trace]).to eq([ { "step" => "gross" } ])
    expect(json[:snapshot].keys).to match_array(%w[paid_ratio compensations pf esi tax arrears rules_unverified
                                                   rule_set_version])
  end
end
