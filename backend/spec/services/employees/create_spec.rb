require "rails_helper"

RSpec.describe Employees::Create do
  let(:eng) { create(:department) }
  let(:fin) { create(:department) }
  let(:designation) { create(:designation, department: eng) }
  let(:actor) { create(:user, :hr_manager, departments: [ eng ]) }
  let(:attributes) do
    { employee_code: "E-1", first_name: "Asha", last_name: "Iyer", email: "asha@example.com", department_id: eng.id,
      designation_id: designation.id, country_code: "IN" }
  end

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "creates the employee and audits department and country" do
    employee = described_class.call(actor:, attributes:)
    expect(employee).to be_persisted
    expect(employee).to have_attributes(employee_code: "E-1", department: eng, country_code: "IN")
    expect(AuditLogger).to have_received(:log).with(action: "employee.create", actor:, resource: employee,
                                                    metadata: { department_id: eng.id, country_code: "IN" })
  end

  it "denies creating an employee outside the actor's scope" do
    other_designation = create(:designation, department: fin)
    expect { described_class.call(actor:, attributes: attributes.merge(department_id: fin.id, designation_id: other_designation.id)) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(Employee, :count)
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "employee.create", resource: nil))
  end

  it "denies an actor without employees.create" do
    expect { described_class.call(actor: create(:user, :auditor), attributes:) }.to raise_error(Pundit::NotAuthorizedError)
  end

  it "raises validation errors and writes no audit entry" do
    expect { described_class.call(actor:, attributes: attributes.merge(email: "not-an-email")) }
      .to raise_error(ActiveRecord::RecordInvalid, /Email/)
    expect(AuditLogger).not_to have_received(:log)
  end

  it "rolls back when the audit entry can't be written" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, attributes:) }.to raise_error(ActiveRecord::RecordInvalid).and not_change(Employee, :count)
  end
end
