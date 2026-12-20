require "rails_helper"

RSpec.describe PayrollRuns::Summary do
  include_context "org fixture"

  let(:april) { payroll_run!(period: Date.new(2026, 4, 1), status: "computed") }
  let(:may) { payroll_run!(period: Date.new(2026, 5, 1), status: "computed") }
  let(:basic) { ->(amount) { line_item("BASIC", "Basic", "earning", amount, 10) } }
  let(:pf) { ->(amount) { line_item("PF_EE", "Provident Fund (employee)", "deduction", amount, 500) } }

  def summary(entries = may.payroll_entries) = described_class.new(may, entries).as_json

  context "with an approved previous run" do
    before do
      payroll_entry!(april, eng_in, net: 1000)
      payroll_entry!(april, fin_in, net: 2000)
      payroll_entry!(april, eng_us, net: 500)
      approve_run!(april)
      payroll_entry!(may, eng_in, gross: 1200, deductions: 150, net: 1050, employer_cost: 1300,
                                  lines: [ pf.(150), basic.(1200) ])
      payroll_entry!(may, fin_in, gross: 3000, deductions: 500, net: 2500, employer_cost: 3200,
                                  lines: [ basic.(3000), pf.(500) ])
      payroll_entry!(may, fin_us, gross: 800, deductions: 0, net: 800, employer_cost: 900)
      payroll_entry!(may, eng_us, status: "error")
    end

    it "totals the ok entries and counts errors" do
      expect(summary[:totals]).to eq(employees: 3, gross: "5000.0", deductions: "650.0", net_pay: "4350.0",
                                     employer_cost: "5400.0", errors: 1)
    end

    it "groups by department and country, ordered by name" do
      expect(summary[:by_department]).to eq([
        { name: "Engineering", employees: 1, gross: "1200.0", net_pay: "1050.0", employer_cost: "1300.0" },
        { name: "Finance", employees: 2, gross: "3800.0", net_pay: "3300.0", employer_cost: "4100.0" }
      ])
      expect(summary[:by_country]).to eq([
        { name: "IN", employees: 2, gross: "4200.0", net_pay: "3550.0", employer_cost: "4500.0" },
        { name: "US", employees: 1, gross: "800.0", net_pay: "800.0", employer_cost: "900.0" }
      ])
    end

    it "sums line items per component in display order" do
      expect(summary[:by_component]).to eq([
        { code: "BASIC", name: "Basic", kind: "earning", amount: "4200.0" },
        { code: "PF_EE", name: "Provident Fund (employee)", kind: "deduction", amount: "650.0" }
      ])
    end

    it "lists employees new to the run and net pay changes of 10% or more" do
      variances = summary[:variances].sort_by { |v| v[:employee_code] }
      expect(variances).to contain_exactly(
        { employee_id: fin_in.id, employee_code: fin_in.employee_code, name: "Fin India", previous_net_pay: "2000.0",
          net_pay: "2500.0", change_percent: "25.0", reason: "net pay changed 25.0%" },
        { employee_id: fin_us.id, employee_code: fin_us.employee_code, name: "Fin States", previous_net_pay: nil,
          net_pay: "800.0", change_percent: nil, reason: "not in April 2026" }
      )
    end

    it "only covers the entries it is given (the viewer's scope)" do
      result = summary(may.payroll_entries.where(employee: [ eng_in ]))
      expect(result[:totals]).to include(employees: 1, gross: "1200.0", errors: 0)
      expect(result[:by_department].map { |d| d[:name] }).to eq([ "Engineering" ])
      expect(result[:variances]).to eq([])
    end
  end

  it "has no variances without an earlier approved run, and zero totals without entries" do
    payroll_entry!(april, eng_in, net: 1000) # computed, not approved
    result = summary
    expect(result[:variances]).to eq([])
    expect(result[:totals]).to eq(employees: 0, gross: "0.0", deductions: "0.0", net_pay: "0.0", employer_cost: "0.0",
                                  errors: 0)
    expect(result.values_at(:by_department, :by_country, :by_component)).to all(eq([]))
  end

  it "lists an employee whose previous net pay was zero" do
    payroll_entry!(april, eng_in, net: 0)
    approve_run!(april)
    payroll_entry!(may, eng_in, net: 1000)
    expect(summary[:variances]).to contain_exactly(include(employee_id: eng_in.id, change_percent: nil,
                                                             reason: "net pay was 0.0 in #{april.label}"))
  end

  it "skips an employee whose net pay stayed at zero" do
    payroll_entry!(april, eng_in, net: 0)
    approve_run!(april)
    payroll_entry!(may, eng_in, net: 0)
    expect(summary[:variances]).to eq([])
  end
end
