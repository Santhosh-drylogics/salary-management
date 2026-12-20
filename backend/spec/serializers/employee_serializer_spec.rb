require "rails_helper"

RSpec.describe EmployeeSerializer do
  let(:department) { build_stubbed(:department, name: "Engineering", code: "ENG") }
  let(:employee) do
    stub_employee(department:, employee_code: "E00042", first_name: "Asha", last_name: "Rao", email: "asha@example.com",
                  country_code: "IN", active: true, pan: "ABCDE1234F", bank_account_number: "123456789012",
                  uan: "100200300400", esi_number: "1234567890", ifsc: "HDFC0001234", work_state: "KA",
                  date_of_joining: Date.new(2024, 1, 15), date_of_leaving: nil, pf_opted_out: false, tax_regime: "new")
  end
  let(:approved) do
    build_stubbed(:compensation, :approved, employee:, salary_structure: nil, effective_from: Date.new(2026, 4, 1),
                                            approved_by: nil, created_by: nil)
  end
  let(:pending) { build_stubbed(:compensation, employee:, salary_structure: nil, created_by: nil) }

  before { allow(employee).to receive(:compensations).and_return([ approved, pending ]) }

  def json(viewer, detail: false) = described_class.new(employee, viewer:, detail:).as_json

  it "serializes the basic record with department and designation" do
    result = json(stub_user)
    expect(result).to include(
      id: employee.id, employee_code: "E00042", first_name: "Asha", last_name: "Rao", full_name: "Asha Rao",
      email: "asha@example.com", country_code: "IN", active: true,
      department: { id: department.id, name: "Engineering", code: "ENG" },
      designation: { id: employee.designation.id, name: employee.designation.name, level: 2 }
    )
    expect(result.keys).not_to include(:statutory, :current_compensation)
  end

  it "embeds the current approved compensation for salaries.read holders" do
    result = json(stub_user(:department_head))
    expect(result[:current_compensation]).to eq(CompensationSerializer.new(approved).as_json)
  end

  it "embeds nil when there is no approved compensation in force" do
    allow(employee).to receive(:compensations).and_return([ pending ])
    expect(json(stub_user(:department_head))).to include(current_compensation: nil)
  end

  describe "statutory details" do
    it "masks PAN and bank account for viewers without employees.pii.read" do
      statutory = json(stub_user(:hr_manager), detail: true)[:statutory]
      expect(statutory).to eq(
        date_of_joining: Date.new(2024, 1, 15), date_of_leaving: nil,
        pan: "ABCDE****F", bank_account_number: "********9012",
        uan: "100200300400", esi_number: "1234567890", ifsc: "HDFC0001234",
        work_state: "KA", work_state_name: "Karnataka", pf_opted_out: false, tax_regime: "new", pii_masked: true
      )
    end

    it "shows full PAN and bank account to employees.pii.read holders" do
      statutory = json(stub_user(:finance_manager), detail: true)[:statutory]
      expect(statutory).to include(pan: "ABCDE1234F", bank_account_number: "123456789012", pii_masked: false)
    end

    it "keeps blank PII blank when masked" do
      employee.pan = nil
      employee.bank_account_number = nil
      statutory = json(stub_user, detail: true)[:statutory]
      expect(statutory).to include(pan: nil, bank_account_number: nil, pii_masked: true)
    end
  end
end
