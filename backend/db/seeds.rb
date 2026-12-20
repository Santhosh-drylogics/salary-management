# Idempotent seeds: permissions/roles from AccessControl::Matrix, salary
# components and structures, the FY 2026-27 statutory rule set, demo org
# data, one demo user per role, and a payroll history (April–November 2026
# approved, December computed and awaiting approval).
# Demo password: Password123!

AccessControl::Seeder.call

departments = {
  "ENG" => "Engineering",
  "FIN" => "Finance",
  "HR" => "Human Resources",
  "SAL" => "Sales"
}.to_h { |code, name| [ code, Department.find_or_create_by!(code:) { |d| d.name = name } ] }

{
  "ENG" => [ [ "Software Engineer", 2 ], [ "Senior Software Engineer", 3 ], [ "Engineering Manager", 5 ] ],
  "FIN" => [ [ "Accountant", 2 ], [ "Finance Controller", 5 ] ],
  "HR" => [ [ "HR Associate", 2 ], [ "HR Business Partner", 4 ] ],
  "SAL" => [ [ "Account Executive", 2 ], [ "Sales Director", 6 ] ]
}.each do |code, list|
  list.each do |name, level|
    Designation.find_or_create_by!(department: departments[code], name:) do |d|
      d.level = level
      d.description = "#{name} in #{departments[code].name}"
    end
  end
end

PASSWORD = "Password123!"
# Finance Manager and Auditor are organization-wide through their roles
# (organization.access_all), so they need no scopes.
demo_users = {
  "superadmin@example.com" => [ "Sam Super", %w[super_admin], [] ],
  "hradmin@example.com" => [ "Hana HR Admin", %w[hr_admin], [] ],
  "hrmanager@example.com" => [ "Hugo HR Manager", %w[hr_manager], [ [ :country, "IN" ] ] ],
  "hrexec@example.com" => [ "Harper HR Exec", %w[hr_executive], [ [ :department, "ENG" ], [ :country, "IN" ] ] ],
  "finance@example.com" => [ "Fiona Finance", %w[finance_manager], [] ],
  "depthead@example.com" => [ "Devi Dept Head", %w[department_head], [ [ :department, "ENG" ] ] ],
  "auditor@example.com" => [ "Aria Auditor", %w[auditor], [] ]
}

users = demo_users.to_h do |email, (name, role_keys, scopes)|
  user = User.find_or_initialize_by(email:)
  user.update!(name:, password: PASSWORD) if user.new_record?
  user.roles = Role.where(key: role_keys)
  user.access_scopes.destroy_all
  scopes.each do |type, value|
    attrs = type == :department ? { department: departments.fetch(value) } : { country_code: value }
    user.access_scopes.create!(scope_type: type, **attrs)
  end
  [ email, user ]
end
hr_admin = users.fetch("hradmin@example.com")
super_admin = users.fetch("superadmin@example.com")
finance = users.fetch("finance@example.com")

# --- Salary components -------------------------------------------------------
components = [
  # code, name, kind, statutory_code, taxable, prorate_on_lop, pf_wage, esi_wage, order
  [ "BASIC", "Basic", "earning", nil, true, true, true, true, 10 ],
  [ "DA", "Dearness Allowance", "earning", nil, true, true, true, true, 15 ],
  [ "HRA", "House Rent Allowance", "earning", nil, true, true, false, true, 20 ],
  [ "CONV", "Conveyance Allowance", "earning", nil, true, true, false, true, 30 ],
  [ "LTA", "Leave Travel Allowance", "earning", nil, true, true, false, true, 40 ],
  [ "SPECIAL", "Special Allowance", "earning", nil, true, true, false, true, 90 ],
  [ "US_BASE", "Base Salary", "earning", nil, true, true, false, false, 10 ],
  [ "PF_EE", "Provident Fund (employee)", "deduction", "pf_employee", false, false, false, false, 500 ],
  [ "ESI_EE", "ESI (employee)", "deduction", "esi_employee", false, false, false, false, 510 ],
  [ "PT", "Professional Tax", "deduction", "pt", false, false, false, false, 520 ],
  [ "TDS", "Income Tax (TDS)", "deduction", "tds", false, false, false, false, 530 ],
  [ "PF_ER", "Provident Fund (employer)", "employer_contribution", "pf_employer", false, false, false, false, 600 ],
  [ "ESI_ER", "ESI (employer)", "employer_contribution", "esi_employer", false, false, false, false, 610 ],
  [ "GRATUITY", "Gratuity", "employer_contribution", "gratuity", false, false, false, false, 620 ]
].to_h do |code, name, kind, statutory_code, taxable, prorate, pf, esi, order|
  c = SalaryComponent.find_or_initialize_by(code:)
  c.update!(name:, kind:, statutory_code:, taxable:, prorate_on_lop: prorate, pf_wage: pf, esi_wage: esi, display_order: order)
  [ code, c ]
end

def seed_structure(name, country, includes_er, rules, components)
  SalaryStructure.find_by(name:, country_code: country, active: true) || SalaryStructure.new(
    name:, country_code: country, ctc_includes_employer_contributions: includes_er,
    description: "Seeded #{name} structure"
  ).tap do |s|
    rules.each_with_index do |(code, calc, value, base), i|
      s.structure_components.build(salary_component: components.fetch(code), calc_type: calc, value:,
                                   base_component: base && components.fetch(base), position: i)
    end
    s.save!
  end
end

standard = seed_structure("Standard India", "IN", true, [
  [ "BASIC", "percent_of_ctc", 40 ], [ "HRA", "percent_of_component", 50, "BASIC" ], [ "CONV", "fixed", 1600 ],
  [ "LTA", "percent_of_component", 8, "BASIC" ], [ "SPECIAL", "balancing", 0 ]
], components)
junior = seed_structure("Junior India", "IN", true, [
  [ "BASIC", "percent_of_ctc", 50 ], [ "HRA", "percent_of_component", 40, "BASIC" ], [ "SPECIAL", "balancing", 0 ]
], components)
us = seed_structure("Standard US", "US", false, [ [ "US_BASE", "balancing", 0 ] ], components)

# --- Statutory rule set ----------------------------------------------------
fy_params = JSON.parse(File.read(Rails.root.join("config/statutory/india_fy2026_27.json")))
rule_set = StatutoryRuleSet.find_or_create_by!(country_code: "IN", financial_year: "2026-27", version: 1) do |r|
  r.params = fy_params
  r.notes = "Seeded defaults – to be verified by Finance (docs/statutory/FY2026-27.md)"
  r.created_by = super_admin
end
StatutoryRuleSets::Activate.call(actor: super_admin, rule_set:) if rule_set.draft?

# --- Employees and compensation --------------------------------------------
FIRST = %w[Asha Ben Chen Dara Eli Farah Gita Ivan Jo Kai Lina Mo Nia Omar Pia Ravi Sana Tara].freeze
STATES = %w[KA MH TN KA].freeze
ctc_base = { "IN" => 900_000, "US" => 95_000 }
fy_start = Date.new(2026, 4, 1)

n = 0
departments.each_value do |dept|
  dept.designations.order(:level).each do |designation|
    %w[IN US].each do |country|
      n += 1
      code = format("EMP%04d", n)
      india = country == "IN"
      employee = Employee.find_or_initialize_by(employee_code: code)
      if employee.new_record?
        employee.assign_attributes(
          first_name: FIRST[n % FIRST.size], last_name: "#{designation.name.split.first}#{n}",
          email: "#{code.downcase}@example.com", department: dept, designation:, country_code: country,
          tax_regime: india && n % 4 == 3 ? "old" : "new"
        )
      end
      # Fill statutory details that are still blank (also upgrades demo employees seeded by older versions).
      # EMP0003 joins mid-year to show proration (only for a fresh employee, not one with older salary history).
      mid_year_joiner = n == 3 && !employee.compensations.exists?
      employee.date_of_joining ||= mid_year_joiner ? Date.new(2026, 8, 18) : Date.new(2023, 1, 1) + (n * 37).days
      if india && employee.work_state.blank?
        employee.assign_attributes(
          pan: format("ABCPE%04dK", n), uan: format("1000%08d", n), work_state: STATES[n % STATES.size],
          bank_account_number: format("50100%07d", n * 7919), ifsc: "HDFC0001234",
          tax_regime: n % 4 == 3 ? "old" : "new"
        )
      end
      employee.save! if employee.new_record? || employee.changed?
      # Compensations migrated from the old `salaries` table have no structure; give these employees a
      # structured compensation from the start of the FY (the old row stays as history).
      next if employee.compensations.where.not(salary_structure_id: nil).exists?

      # EMP0001 is on a junior salary that is ESI-eligible.
      ctc = n == 1 ? 216_000 : (ctc_base[country] * (1 + (designation.level * 0.35))).round(-3)
      structure = india ? (n == 1 ? junior : standard) : us
      employee.compensations.create!(
        annual_ctc: ctc, currency: india ? "INR" : "USD", effective_from: [ employee.date_of_joining, fy_start ].max,
        salary_structure: structure, status: :approved, created_by: hr_admin, approved_by: super_admin, approved_at: Time.current
      )
      next unless n.even?

      employee.compensations.create!(annual_ctc: (ctc * 1.1).round(-3), currency: india ? "INR" : "USD",
                                     effective_from: Date.new(2027, 1, 1), salary_structure: structure,
                                     status: :pending, created_by: hr_admin)
    end
  end
end

# Old-regime employees declare investments and rent.
Employee.india.where(tax_regime: "old").find_each do |e|
  TaxDeclaration.find_or_create_by!(employee: e, financial_year: "2026-27") do |d|
    d.regime = "old"
    d.items = { "80C" => "100000", "80D" => "25000" }
    d.monthly_rent = 25_000
    d.metro_city = e.work_state == "MH"
    d.entered_by = hr_admin
  end
end

# --- Payroll history ----------------------------------------------------------
# Two LOP days for one employee in October, a festival bonus in November.
previous_adapter = ActiveJob::Base.queue_adapter
ActiveJob::Base.queue_adapter = :inline
history = ENV["SEED_PAYROLL_HISTORY"] == "0" ? [] : (4..12)
Current.set(user: hr_admin) do
  history.each do |month|
    period = Date.new(2026, month, 1)
    run = PayrollRun.find_by(period:)
    next if run&.approved? || (run && month == 12)

    # A run left unapproved by an interrupted seed is recomputed and approved below.
    run ||= PayrollRuns::Create.call(actor: hr_admin, period:)
    if month == 10
      PayrollRuns::SaveInput.call(actor: hr_admin, run:, employee: Employee.find_by!(employee_code: "EMP0005"),
                                  attributes: { "lop_days" => 2 })
    end
    if month == 11
      PayrollRuns::SaveInput.call(actor: hr_admin, run:, employee: Employee.find_by!(employee_code: "EMP0007"),
                                  attributes: { "items" => [ { "label" => "Festival bonus", "kind" => "earning", "amount" => "15000" } ] })
    end
    PayrollRuns::Compute.call(actor: hr_admin, run:) # jobs run inline while seeding
    run.reload
    PayrollRuns::Approve.call(actor: finance, run:) if month < 12
  end
end
ActiveJob::Base.queue_adapter = previous_adapter

puts "Seeded #{Permission.count} permissions, #{Role.count} roles, #{User.count} users, #{Employee.count} employees, " \
     "#{Compensation.count} compensations, #{PayrollRun.count} payroll runs " \
     "(#{PayrollRun.approved.count} approved). Demo password: #{PASSWORD}"
