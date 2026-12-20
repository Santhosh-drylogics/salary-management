# Builders for model specs (spec/models) for records that have no factory.
# Each returns a saved record; pass attribute overrides as keywords.
module ModelHelpers
  def make_payroll_run(period: Date.new(2026, 4, 1), **attrs)
    PayrollRun.create!(period:, statutory_rule_set: attrs.delete(:statutory_rule_set) || create(:statutory_rule_set),
                       prepared_by: attrs.delete(:prepared_by) || create(:user), **attrs)
  end

  def make_payroll_entry(run: make_payroll_run, employee: create(:employee), **attrs)
    PayrollEntry.create!(payroll_run: run, employee:, **attrs)
  end

  def make_line_item(entry, code:, kind: "earning", amount: 100, display_order: 100)
    entry.payroll_line_items.create!(component_code: code, name: code.titleize, kind:, amount:, display_order:)
  end

  # Expects the block to be rejected by the payroll lock triggers. Runs it in
  # a savepoint so the test transaction stays usable afterwards.
  def expect_locked(&block)
    expect { ActiveRecord::Base.transaction(requires_new: true, &block) }
      .to raise_error(ActiveRecord::StatementInvalid, /approved and locked/)
  end

  # Moves a run to approved with a plain UPDATE (the trigger only blocks
  # changes made after approval).
  def approve!(run)
    run.update!(status: "approved", approved_at: Time.current)
    run
  end
end

RSpec.configure do |config|
  config.include ModelHelpers, type: :model
end
