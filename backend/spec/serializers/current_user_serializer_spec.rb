require "rails_helper"

RSpec.describe CurrentUserSerializer do
  let(:eng) { build_stubbed(:department, name: "Engineering", code: "ENG") }
  let(:user) do
    stub_user(:hr_manager, departments: [ eng ], countries: %w[US IN], name: "Hema Manager", email: "hema@example.com")
  end
  let(:roles) { [ Role.new(key: "hr_manager", name: "HR Manager") ] }

  before do
    allow(user).to receive(:roles).and_return(double(order: roles))
    allow(Department).to receive(:where).with(id: [ eng.id ]).and_return(double(order: [ eng ]))
    allow(user).to receive(:employee).and_return(nil)
  end

  it "serializes identity, roles, sorted permissions and access scopes" do
    expect(described_class.new(user).as_json).to eq(
      id: user.id, name: "Hema Manager", email: "hema@example.com",
      roles: [ { key: "hr_manager", name: "HR Manager" } ],
      permissions: AccessControl::Matrix::ROLE_PERMISSIONS["hr_manager"].sort,
      org_wide: false,
      access_scopes: { departments: [ { id: eng.id, name: "Engineering", code: "ENG" } ], countries: %w[IN US] },
      employee: nil
    )
    expect(user.roles).to have_received(:order).with(:name)
  end

  it "reports organization-wide access" do
    auditor = stub_user(:auditor)
    allow(auditor).to receive_messages(roles: double(order: []), employee: nil)
    allow(Department).to receive(:where).with(id: []).and_return(double(order: []))

    json = described_class.new(auditor).as_json
    expect(json).to include(org_wide: true, access_scopes: { departments: [], countries: [] })
  end

  it "embeds the user's own employee record, seen with the user's permissions" do
    employee = stub_employee(department: eng, pan: "ABCDE1234F")
    allow(employee).to receive(:compensations).and_return([])
    allow(user).to receive(:employee).and_return(employee)

    json = described_class.new(user).as_json
    expect(json[:employee]).to eq(EmployeeSerializer.new(employee, viewer: user).as_json)
    expect(json[:employee]).to include(id: employee.id, current_compensation: nil)
  end
end
