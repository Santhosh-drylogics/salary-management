require "rails_helper"

RSpec.describe PayrollRuns::Create do
  let(:actor) { create(:user, :hr_admin) }
  let!(:rule_set) { PayrollFixtures.rule_set! }

  before { allow(AuditLogger).to receive(:log) }

  it "opens a draft run for the first of the month and audits it" do
    run = described_class.call(actor:, period: "2026-05-17")

    expect(run).to be_persisted.and be_draft
    expect(run.period).to eq(Date.new(2026, 5, 1))
    expect(run.statutory_rule_set).to eq(rule_set)
    expect(run.prepared_by).to eq(actor)
    expect(AuditLogger).to have_received(:log).with(
      action: "payroll_run.create", actor:, resource: run,
      metadata: { period: "2026-05-01", statutory_rule_set_id: rule_set.id, rule_set_version: rule_set.version }
    )
  end

  it "allows the next month once the previous run is approved" do
    approve_run!(payroll_run!(period: Date.new(2026, 4, 1), status: "computed"))
    expect(described_class.call(actor:, period: Date.new(2026, 5, 1)).period).to eq(Date.new(2026, 5, 1))
  end

  it "re-authorizes the actor (an in-scope HR manager can't create runs)" do
    hr_manager = create(:user, :hr_manager, countries: [ "IN" ])
    allow(AuditLogger).to receive(:denied)

    expect { described_class.call(actor: hr_manager, period: Date.new(2026, 4, 1)) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(PayrollRun, :count)
    expect(AuditLogger).to have_received(:denied)
      .with(action: "payroll_run.create", actor: hr_manager, resource: nil,
            metadata: { query: "create?", source: "PayrollRuns::Create" })
  end

  it "needs an active statutory rule set for the financial year" do
    expect { described_class.call(actor:, period: Date.new(2027, 4, 1)) }
      .to raise_error(ApplicationService::Invalid, "No active statutory rule set for FY 2027-28")
    expect(AuditLogger).not_to have_received(:log)
  end

  it "refuses a second run for the same month" do
    payroll_run!(period: Date.new(2026, 4, 1))
    expect { described_class.call(actor:, period: Date.new(2026, 4, 9)) }
      .to raise_error(ApplicationService::Invalid, "A payroll run for April 2026 already exists")
  end

  it "refuses a month earlier than an existing run" do
    payroll_run!(period: Date.new(2026, 6, 1))
    expect { described_class.call(actor:, period: Date.new(2026, 5, 1)) }
      .to raise_error(ApplicationService::Invalid, /later month already has a payroll run/)
  end

  it "refuses while an earlier run is not approved, naming the oldest one" do
    payroll_run!(period: Date.new(2026, 4, 1), status: "computed")
    expect { described_class.call(actor:, period: Date.new(2026, 5, 1)) }
      .to raise_error(ApplicationService::Invalid, "Approve the April 2026 run first")
      .and not_change(PayrollRun, :count)
  end
end
