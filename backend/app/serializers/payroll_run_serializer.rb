# frozen_string_literal: true

class PayrollRunSerializer
  def initialize(run, viewer:)
    @run = run
    @viewer = viewer
  end

  def as_json(*)
    r = @run
    policy = PayrollRunPolicy.new(@viewer, r)
    {
      id: r.id, period: r.period, label: r.label, financial_year: r.financial_year, status: r.status,
      needs_recompute: r.needs_recompute, progress: r.progress, computed_at: r.computed_at, approved_at: r.approved_at,
      prepared_by: r.prepared_by && { id: r.prepared_by.id, name: r.prepared_by.name },
      approved_by: r.approved_by && { id: r.approved_by.id, name: r.approved_by.name },
      statutory_rule_set: { id: r.statutory_rule_set_id, version: r.statutory_rule_set.version,
                            financial_year: r.statutory_rule_set.financial_year, unverified: r.statutory_rule_set.unverified? },
      # Organization-wide totals only for organization-wide viewers; others use the scoped summary.
      totals: @viewer.org_wide? ? r.totals : nil,
      can: { compute: policy.compute?, approve: policy.approve?, destroy: policy.destroy?, edit_inputs: policy.edit_inputs?,
             reconcile: policy.reconcile? }
    }
  end
end
