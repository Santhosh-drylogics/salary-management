require "rails_helper"

RSpec.describe Employees::Update do
  let(:eng) { create(:department) }
  let(:fin) { create(:department) }
  let(:employee) { create(:employee, department: eng, first_name: "Old", country_code: "IN") }
  let(:actor) { create(:user, :hr_manager, departments: [ eng ]) }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  it "saves the change and audits each changed attribute as from/to" do
    described_class.call(actor:, employee:, attributes: { first_name: "New", work_state: "KA" })
    expect(employee.reload).to have_attributes(first_name: "New", work_state: "KA")
    expect(AuditLogger).to have_received(:log).with(
      action: "employee.update", actor:, resource: employee,
      metadata: { changes: { "first_name" => { from: "Old", to: "New" }, "work_state" => { from: nil, to: "KA" } } }
    )
  end

  it "denies an actor whose scope does not cover the employee" do
    outsider = create(:user, :hr_manager, departments: [ fin ])
    expect { described_class.call(actor: outsider, employee:, attributes: { first_name: "X" }) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(employee.reload.first_name).to eq("Old")
  end

  it "re-checks with the new values, so a scoped user can't move an employee out of their scope" do
    fin_designation = create(:designation, department: fin)
    expect { described_class.call(actor:, employee:, attributes: { department_id: fin.id, designation_id: fin_designation.id }) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(employee.reload.department).to eq(eng)
    expect(AuditLogger).to have_received(:denied).once
    expect(AuditLogger).not_to have_received(:log)
  end

  it "raises validation errors" do
    expect { described_class.call(actor:, employee:, attributes: { pan: "BAD" }) }.to raise_error(ActiveRecord::RecordInvalid, /Pan/)
  end

  it "rolls back when the audit entry can't be written" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { described_class.call(actor:, employee:, attributes: { first_name: "New" }) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Employee.find(employee.id).first_name).to eq("Old")
  end
end
