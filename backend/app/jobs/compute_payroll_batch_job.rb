# frozen_string_literal: true

# Computes one batch of employees and writes their entries. Idempotent: a
# retried batch replaces its own entries. One employee's error is recorded
# on their entry and never fails the batch.
class ComputePayrollBatchJob < ApplicationJob
  queue_as :payroll

  def perform(run_id, employee_ids)
    run = PayrollRun.includes(:statutory_rule_set).find(run_id)
    return unless run.computing?

    loader = PayrollRuns::ContextLoader.new(run)
    entries = []
    loader.each(employee_ids) do |employee, context|
      entries << build_entry(run, employee, context)
    end

    ok = entries.count { |e| e[:row][:status] == "ok" }
    PayrollRun.transaction do
      run.payroll_entries.where(employee_id: employee_ids).delete_all
      persist(entries)
      PayrollRun.where(id: run.id).update_counters(computed_count: ok, error_count: entries.size - ok)
    end
    self.class.finalize(run.reload)
  rescue StandardError => e
    PayrollRun.where(id: run_id, status: "computing").update_all(status: "failed", totals: { error: e.message }, updated_at: Time.current)
    raise
  end

  # Once every employee is accounted for, store totals and mark computed.
  def self.finalize(run)
    PayrollRun.transaction do
      run.lock!
      next unless run.computing? && run.computed_count + run.error_count >= run.total_employees

      ok = run.payroll_entries.where(status: "ok")
      sums = ok.pick(Arel.sql("COALESCE(SUM(gross),0), COALESCE(SUM(total_deductions),0), COALESCE(SUM(net_pay),0), COALESCE(SUM(employer_cost),0)"))
      run.update!(status: :computed, computed_at: Time.current,
                  totals: { gross: sums[0].to_s, deductions: sums[1].to_s, net_pay: sums[2].to_s, employer_cost: sums[3].to_s })
    end
  end

  private

  def build_entry(run, employee, context)
    now = Time.current
    base = { payroll_run_id: run.id, employee_id: employee.id, created_at: now, updated_at: now, paid_days: 0, lop_days: 0,
             gross: 0, total_deductions: 0, net_pay: 0, employer_cost: 0 }
    if context.is_a?(Payroll::Error)
      return { row: base.merge(status: "error", error: context.message, snapshot: {}, trace: []), lines: [] }
    end

    result = Payroll::Calculator.call(context)
    snapshot = result.snapshot.merge(
      statutory_rule_set_id: run.statutory_rule_set_id, rule_set_version: run.statutory_rule_set.version,
      employee: { code: employee.employee_code, name: employee.full_name, department_id: employee.department_id,
                  designation_id: employee.designation_id, work_state: employee.work_state, tax_regime: employee.tax_regime },
      arrears: Array(context.arrears).map { |a| { entry_id: a[:entry_id], compensation_id: a[:compensation_id], label: a[:label], amount: a[:amount].to_s } }
    )
    {
      row: base.merge(status: "ok", error: nil, paid_days: result.paid_days, lop_days: result.lop_days, gross: result.gross,
                      total_deductions: result.total_deductions, net_pay: result.net_pay, employer_cost: result.employer_cost,
                      snapshot:, trace: result.trace),
      lines: result.lines.map do |l|
        { component_code: l.code, name: l.name, kind: l.kind, amount: l.amount, taxable: l.taxable, display_order: l.display_order }
      end
    }
  rescue Payroll::Error => e
    { row: base.merge(status: "error", error: e.message, snapshot: {}, trace: []), lines: [] }
  end

  def persist(entries)
    return if entries.empty?

    ids = PayrollEntry.insert_all!(entries.map { |e| e[:row] }, returning: %i[id employee_id]).rows.to_h { |id, emp| [ emp, id ] }
    lines = entries.flat_map { |e| e[:lines].map { |l| l.merge(payroll_entry_id: ids.fetch(e[:row][:employee_id])) } }
    PayrollLineItem.insert_all!(lines) if lines.any?
  end
end
