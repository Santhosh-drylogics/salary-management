require "rails_helper"

RSpec.describe PayrollRunSerializer do
  let(:preparer) { build_stubbed(:user, name: "Hari Admin") }
  let(:rule_set) { StatutoryRuleSet.new(id: 4, version: 2, financial_year: "2026-27", params: { "unverified" => true }) }
  let(:totals) { { "gross" => "100.0", "net_pay" => "90.0" } }
  let(:run) do
    PayrollRun.new(id: 1, period: Date.new(2026, 4, 1), status: "computed", needs_recompute: false, total_employees: 3,
                   computed_count: 2, error_count: 1, computed_at: Time.zone.parse("2026-04-28 12:00"),
                   statutory_rule_set: rule_set, prepared_by: preparer, totals:)
  end

  it "serializes the run, its rule set and the viewer's allowed actions" do
    viewer = stub_user(:finance_manager)

    expect(described_class.new(run, viewer:).as_json).to eq(
      id: 1, period: Date.new(2026, 4, 1), label: "April 2026", financial_year: "2026-27", status: "computed",
      needs_recompute: false, progress: { total: 3, computed: 2, errors: 1 },
      computed_at: Time.zone.parse("2026-04-28 12:00"), approved_at: nil,
      prepared_by: { id: preparer.id, name: "Hari Admin" }, approved_by: nil,
      statutory_rule_set: { id: 4, version: 2, financial_year: "2026-27", unverified: true },
      totals:,
      can: { compute: false, approve: true, destroy: false, edit_inputs: false, reconcile: false }
    )
  end

  it "shows preparer actions to HR Admin" do
    json = described_class.new(run, viewer: stub_user(:hr_admin)).as_json
    expect(json[:can]).to eq(compute: true, approve: false, destroy: true, edit_inputs: true, reconcile: true)
  end

  it "hides organization-wide totals from scoped viewers" do
    json = described_class.new(run, viewer: stub_user(:department_head, departments: [ 1 ])).as_json
    expect(json[:totals]).to be_nil
    expect(json[:can].values).to all(be false)
  end

  it "includes the approver once approved" do
    approver = build_stubbed(:user, name: "Fiona Finance")
    run.assign_attributes(status: "approved", approved_by: approver, approved_at: Time.zone.parse("2026-04-29 09:00"))
    rule_set.params = {}

    json = described_class.new(run, viewer: stub_user(:auditor)).as_json
    expect(json).to include(approved_by: { id: approver.id, name: "Fiona Finance" }, status: "approved")
    expect(json[:statutory_rule_set][:unverified]).to be false
  end
end
