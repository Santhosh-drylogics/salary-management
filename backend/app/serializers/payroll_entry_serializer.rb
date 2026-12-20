# frozen_string_literal: true

class PayrollEntrySerializer
  def initialize(entry, detail: false)
    @entry = entry
    @detail = detail
  end

  def as_json(*)
    e = @entry
    json = {
      id: e.id, payroll_run_id: e.payroll_run_id, status: e.status, error: e.error,
      employee: { id: e.employee.id, employee_code: e.employee.employee_code, full_name: e.employee.full_name,
                  department: e.employee.department.name },
      paid_days: e.paid_days.to_s, lop_days: e.lop_days.to_s, gross: e.gross.to_s, total_deductions: e.total_deductions.to_s,
      net_pay: e.net_pay.to_s, employer_cost: e.employer_cost.to_s
    }
    if @detail
      json[:lines] = e.payroll_line_items.map do |l|
        { code: l.component_code, name: l.name, kind: l.kind, amount: l.amount.to_s, taxable: l.taxable }
      end
      json[:trace] = e.trace
      json[:snapshot] = e.snapshot.slice("paid_ratio", "compensations", "pf", "esi", "tax", "arrears", "rules_unverified", "rule_set_version")
    end
    json
  end
end
