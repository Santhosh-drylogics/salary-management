# frozen_string_literal: true

class EmployeeSerializer
  def initialize(employee, viewer:, detail: false)
    @employee = employee
    @viewer = viewer
    @detail = detail
  end

  def as_json(*)
    e = @employee
    json = {
      id: e.id, employee_code: e.employee_code, first_name: e.first_name, last_name: e.last_name,
      full_name: e.full_name, email: e.email, country_code: e.country_code, active: e.active,
      department: { id: e.department.id, name: e.department.name, code: e.department.code },
      designation: { id: e.designation.id, name: e.designation.name, level: e.designation.level }
    }
    json[:statutory] = statutory if @detail
    # Salary data is only embedded for viewers allowed to read salaries.
    if @viewer.permission?("salaries.read")
      current = e.current_compensation
      json[:current_compensation] = current && CompensationSerializer.new(current).as_json
    end
    json
  end

  private

  # PAN and bank account are masked unless the viewer may read PII.
  def statutory
    e = @employee
    full = EmployeePolicy.new(@viewer, e).read_pii?
    {
      date_of_joining: e.date_of_joining, date_of_leaving: e.date_of_leaving,
      pan: full ? e.pan : India.mask(e.pan, visible_start: 5, visible_end: 1),
      bank_account_number: full ? e.bank_account_number : India.mask(e.bank_account_number, visible_start: 0, visible_end: 4),
      uan: e.uan, esi_number: e.esi_number, ifsc: e.ifsc,
      work_state: e.work_state, work_state_name: India::STATES[e.work_state],
      pf_opted_out: e.pf_opted_out, tax_regime: e.tax_regime, pii_masked: !full
    }
  end
end
