# frozen_string_literal: true

class CompensationSerializer
  def initialize(compensation) = @compensation = compensation

  def as_json(*)
    c = @compensation
    {
      id: c.id, employee_id: c.employee_id, annual_ctc: c.annual_ctc.to_s, monthly_ctc: c.monthly_ctc.to_s,
      currency: c.currency, effective_from: c.effective_from, status: c.status,
      salary_structure: c.salary_structure && { id: c.salary_structure.id, name: c.salary_structure.name,
                                                version: c.salary_structure.version },
      created_by: c.created_by && { id: c.created_by.id, name: c.created_by.name },
      approved_by: c.approved_by && { id: c.approved_by.id, name: c.approved_by.name },
      approved_at: c.approved_at
    }
  end
end
