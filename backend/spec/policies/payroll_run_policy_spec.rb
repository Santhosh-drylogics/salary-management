require "rails_helper"

RSpec.describe PayrollRunPolicy do
  let(:preparer) { stub_user(:hr_admin) }
  let(:approver) { stub_user(:finance_manager) }

  def run(status, prepared_by: preparer) = PayrollRun.new(id: 1, status:, prepared_by_id: prepared_by.id)

  it "lets payroll.read holders view and export runs" do
    %i[hr_executive department_head auditor finance_manager].each do |role|
      expect(described_class.new(stub_user(role), run("draft"))).to permit_actions(%i[index show export])
    end
    expect(described_class.new(stub_user(:hr_executive, active: false), run("draft"))).to forbid_action(:index)
  end

  describe "preparing (create / compute / destroy / reconcile)" do
    it "needs payroll.prepare and organization-wide access" do
      expect(described_class.new(preparer, PayrollRun)).to permit_actions(%i[create reconcile])
      expect(described_class.new(stub_user(permissions: %w[payroll.prepare]), PayrollRun))
        .to forbid_actions(%i[create reconcile])
      expect(described_class.new(approver, PayrollRun)).to forbid_actions(%i[create reconcile])
    end

    it "computes runs that are not approved or already computing" do
      %w[draft computed failed].each { |s| expect(described_class.new(preparer, run(s))).to permit_action(:compute) }
      %w[approved computing].each { |s| expect(described_class.new(preparer, run(s))).to forbid_action(:compute) }
      expect(described_class.new(approver, run("draft"))).to forbid_action(:compute)
    end

    it "deletes draft, failed and computed runs only" do
      %w[draft failed computed].each { |s| expect(described_class.new(preparer, run(s))).to permit_action(:destroy) }
      %w[computing approved].each { |s| expect(described_class.new(preparer, run(s))).to forbid_action(:destroy) }
    end

    it "refuses record checks on something that is not a run" do
      expect(described_class.new(preparer, PayrollRun)).to forbid_actions(%i[compute destroy approve edit_inputs])
    end
  end

  describe "#approve?" do
    it "lets an organization-wide payroll.approve holder approve a computed run" do
      expect(described_class.new(approver, run("computed"))).to permit_action(:approve)
    end

    it "refuses runs that are not computed" do
      %w[draft computing failed approved].each do |s|
        expect(described_class.new(approver, run(s))).to forbid_action(:approve)
      end
    end

    it "refuses the preparer (maker-checker)" do
      super_admin = stub_user(:super_admin)
      expect(described_class.new(super_admin, run("computed", prepared_by: super_admin))).to forbid_action(:approve)
      expect(described_class.new(super_admin, run("computed"))).to permit_action(:approve)
    end

    it "needs organization-wide access" do
      scoped = stub_user(permissions: %w[payroll.approve])
      expect(described_class.new(scoped, run("computed"))).to forbid_action(:approve)
    end

    it "refuses HR Admin, who lacks payroll.approve" do
      expect(described_class.new(preparer, run("computed", prepared_by: approver))).to forbid_action(:approve)
    end
  end

  describe "#edit_inputs?" do
    it "lets payroll.inputs holders edit inputs while the run is open" do
      user = stub_user(:hr_executive)
      %w[draft computed failed].each { |s| expect(described_class.new(user, run(s))).to permit_action(:edit_inputs) }
      %w[approved computing].each { |s| expect(described_class.new(user, run(s))).to forbid_action(:edit_inputs) }
      expect(described_class.new(approver, run("draft"))).to forbid_action(:edit_inputs)
    end
  end

  describe "Scope" do
    it "returns every run to payroll.read holders and none otherwise" do
      expect(described_class::Scope.new(stub_user(:department_head), PayrollRun).resolve).to eq(PayrollRun.all)
      expect(described_class::Scope.new(stub_user(permissions: %w[employees.read]), PayrollRun).resolve)
        .to eq(PayrollRun.none)
    end
  end
end
