require "rails_helper"

RSpec.describe ExportFilePolicy do
  let(:owner) { stub_user(:hr_executive) }
  def export_for(user) = ExportFile.new(id: 1, kind: "payroll_register_xlsx", requested_by_id: user.id)

  it "lets anyone signed in list their files" do
    expect(described_class.new(stub_user, ExportFile)).to permit_action(:index)
  end

  it "lets only the requester see, download and delete a file" do
    file = export_for(owner)
    expect(described_class.new(owner, file)).to permit_actions(%i[show download destroy])
    expect(described_class.new(stub_user(:super_admin), file)).to forbid_actions(%i[show download destroy])
  end

  it "forbids show for anything that is not an export file" do
    expect(described_class.new(owner, ExportFile)).to forbid_action(:show)
  end

  describe "#create?" do
    it "needs payroll.read for a payroll register" do
      expect(described_class.new(stub_user(:department_head), :payroll_register_xlsx)).to permit_action(:create)
      expect(described_class.new(stub_user(permissions: %w[salaries.read]), :payroll_register_xlsx))
        .to forbid_action(:create)
    end

    it "needs salaries.read for bulk breakdowns" do
      %i[bulk_breakdown_xlsx bulk_breakdown_pdf].each do |kind|
        expect(described_class.new(stub_user(permissions: %w[salaries.read]), kind)).to permit_action(:create)
        expect(described_class.new(stub_user(permissions: %w[payroll.read]), kind)).to forbid_action(:create)
      end
    end

    it "refuses unknown kinds" do
      expect(described_class.new(stub_user(:super_admin), :employee_csv)).to forbid_action(:create)
    end
  end

  it "scopes to the user's own files" do
    expect(described_class::Scope.new(owner, ExportFile).resolve.where_values_hash)
      .to eq("requested_by_id" => owner.id)
  end
end
