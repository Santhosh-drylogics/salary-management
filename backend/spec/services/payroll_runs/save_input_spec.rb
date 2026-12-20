require "rails_helper"

RSpec.describe PayrollRuns::SaveInput do
  let(:eng) { create(:department, name: "Engineering") }
  let(:fin) { create(:department, name: "Finance") }
  let(:employee) { create(:employee, department: eng) }
  let(:actor) { create(:user, :hr_manager, departments: [ eng ]) }
  let(:run) { payroll_run!(status: "draft") }

  before do
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  def save(attributes = nil, who: actor, **attrs)
    described_class.call(actor: who, run:, employee:, attributes: attributes || attrs)
  end

  it "creates the input with normalized items and audits before/after" do
    input = save(lop_days: 2.5, payroll_run_id: 0, items: [
      { label: "  Bonus ", kind: "earning", amount: " 1500.50 " },
      { "label" => "Canteen", "kind" => "deduction", "amount" => 200, "taxable" => "false" },
      { label: "Gift", kind: "earning", amount: "10", taxable: "0" },
      { label: "Award", kind: "earning", amount: "5", taxable: nil }
    ])

    expect(input).to be_persisted
    expect(input.payroll_run).to eq(run)
    expect(input.updated_by).to eq(actor)
    expect(input.lop_days).to eq(2.5)
    expect(input.items).to eq([
      { "label" => "Bonus", "kind" => "earning", "amount" => "1500.50", "taxable" => true },
      { "label" => "Canteen", "kind" => "deduction", "amount" => "200", "taxable" => false },
      { "label" => "Gift", "kind" => "earning", "amount" => "10", "taxable" => false },
      { "label" => "Award", "kind" => "earning", "amount" => "5", "taxable" => true }
    ])
    expect(AuditLogger).to have_received(:log).with(
      action: "payroll_input.save", actor:, resource: input,
      metadata: { payroll_run_id: run.id, employee_id: employee.id,
                  before: { "lop_days" => "0.0", "items" => [] },
                  after: { "lop_days" => "2.5", "items" => input.items } }
    )
  end

  it "updates the existing input, keeping attributes that were not given" do
    existing = run.payroll_inputs.create!(employee:, lop_days: 1,
                                          items: [ { "label" => "Bonus", "kind" => "earning", "amount" => "100", "taxable" => true } ])

    expect { save({ "lop_days" => 3 }) }.not_to change(PayrollInput, :count)
    existing.reload
    expect(existing.lop_days).to eq(3)
    expect(existing.items.first["label"]).to eq("Bonus")
    expect(AuditLogger).to have_received(:log)
      .with(hash_including(resource: existing, metadata: hash_including(before: { "lop_days" => "1.0", "items" => existing.items })))
  end

  it "keeps LOP days when only items are given and accepts empty items" do
    run.payroll_inputs.create!(employee:, lop_days: 4)
    expect(save(items: nil).lop_days).to eq(4)
    expect(PayrollInput.find_by(employee:).items).to eq([])
  end

  it "does not flag a draft run for recompute" do
    save(lop_days: 1)
    expect(run.reload.needs_recompute).to be false
  end

  %w[computed failed].each do |status|
    it "flags a #{status} run for recompute" do
      run.update!(status:)
      save(lop_days: 1)
      expect(run.reload.needs_recompute).to be true
    end
  end

  it "rejects invalid items without saving or flagging the run" do
    run.update!(status: "computed")
    expect { save(items: [ { label: "", kind: "bonus", amount: "-1" } ]) }
      .to raise_error(ActiveRecord::RecordInvalid, /row 1 needs a label/).and not_change(PayrollInput, :count)
    expect(run.reload.needs_recompute).to be false
  end

  it "rolls back the input and the recompute flag when auditing fails" do
    run.update!(status: "computed")
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { save(lop_days: 1) }.to raise_error(ActiveRecord::RecordInvalid).and not_change(PayrollInput, :count)
    expect(run.reload.needs_recompute).to be false
  end

  it "refuses an actor whose scope does not cover the employee" do
    outsider = create(:user, :hr_manager, departments: [ fin ])
    expect { save({ lop_days: 1 }, who: outsider) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(PayrollInput, :count)
    expect(AuditLogger).to have_received(:denied)
      .with(action: "payroll_input.save", actor: outsider, resource: nil,
            metadata: { query: "update?", source: "PayrollRuns::SaveInput" })
  end

  it "refuses edits to an approved run's input, naming the existing input in the denial" do
    input = run.payroll_inputs.create!(employee:, lop_days: 1)
    run.update!(status: "computed")
    approve_run!(run)
    expect { save(lop_days: 5) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(input.reload.lop_days).to eq(1)
    expect(AuditLogger).to have_received(:denied).with(hash_including(resource: input))
  end

  it "refuses an actor without payroll.inputs" do
    expect { save({ lop_days: 1 }, who: create(:user, :finance_manager)) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError)
  end
end
