require "rails_helper"

RSpec.describe ReferenceDataPolicy do
  it "requires a subclass to name its manage permission" do
    policy = described_class.new(stub_user(permissions: %w[departments.manage]), Department)
    expect { policy.create? }.to raise_error(NotImplementedError, /must name its manage permission/)
  end

  it "is the base of the department and designation policies" do
    expect([ DepartmentPolicy, DesignationPolicy ]).to all(be < described_class)
    expect(DepartmentPolicy::Scope).to be(described_class::Scope)
  end
end
