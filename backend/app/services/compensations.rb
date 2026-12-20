# frozen_string_literal: true

module Compensations
  # The structure must be able to produce a breakdown for the CTC (e.g. the
  # fixed components must not exceed it). Adds a validation error otherwise.
  def self.check_structure_fits!(compensation)
    return if compensation.salary_structure.nil? || compensation.annual_ctc.to_d <= 0

    PayrollSettings.breakdown(structure: compensation.salary_structure, annual_ctc: compensation.annual_ctc,
                              employee: compensation.employee,
                              rules: PayrollSettings.rules_for(compensation.effective_from || Date.current))
  rescue Payroll::Error => e
    compensation.errors.add(:annual_ctc, e.message)
    raise ActiveRecord::RecordInvalid, compensation
  end
end
