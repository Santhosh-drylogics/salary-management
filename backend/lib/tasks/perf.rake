# frozen_string_literal: true

namespace :perf do
  desc "Benchmark payroll compute + register on N synthetic employees (default 10000) in a throwaway database"
  task payroll: :environment do
    abort "Run with RAILS_ENV=test (uses the test database, which is wiped)" unless Rails.env.test?

    count = ENV.fetch("N", 10_000).to_i
    ActiveJob::Base.queue_adapter = :inline
    tables = ActiveRecord::Base.connection.tables - %w[schema_migrations ar_internal_metadata]
    ActiveRecord::Base.connection.truncate_tables(*tables)
    at_exit { ActiveRecord::Base.connection.truncate_tables(*tables) } # leave the test database empty for the specs
    ENV["SEED_PAYROLL_HISTORY"] = "0"
    load Rails.root.join("db/seeds.rb") # roles, structures, the rule set and the demo employees
    actor = User.find_by!(email: "hradmin@example.com")
    approver = User.find_by!(email: "finance@example.com")
    dept = Department.first
    designation = dept.designations.first
    structure = SalaryStructure.find_by!(name: "Standard India")

    puts "Creating #{count} employees…"
    now = Time.current
    rows = (1..count).map do |i|
      { employee_code: format("PERF%06d", i), first_name: "Perf", last_name: i.to_s, email: "perf#{i}@example.com",
        department_id: dept.id, designation_id: designation.id, country_code: "IN", active: true, work_state: %w[KA MH TN][i % 3],
        tax_regime: i.even? ? "new" : "old", date_of_joining: Date.new(2024, 1, 1), created_at: now, updated_at: now }
    end
    ids = rows.each_slice(2000).flat_map { |batch| Employee.insert_all!(batch, returning: :id).rows.flatten }
    Compensation.insert_all!(ids.each_with_index.map do |id, i|
      { employee_id: id, annual_ctc: 600_000 + (i % 50) * 50_000, currency: "INR", effective_from: Date.new(2026, 4, 1),
        status: "approved", salary_structure_id: structure.id, created_by_id: actor.id, approved_by_id: approver.id,
        approved_at: now, created_at: now, updated_at: now }
    end)

    Current.set(user: actor) do
      run = PayrollRuns::Create.call(actor:, period: Date.new(2026, 4, 1))
      queries = 0
      counter = ->(*) { queries += 1 }
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { PayrollRuns::Compute.call(actor:, run:) }
      end
      compute = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      run.reload
      puts format("Compute: %d employees in %.1fs (%d errors, %d SQL queries ≈ %.2f per employee)",
                  run.computed_count, compute, run.error_count, queries, queries.to_f / [ run.computed_count, 1 ].max)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      Exports::PayrollRegister.xlsx(run:, entries: run.payroll_entries)
      register = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      puts format("Payroll register .xlsx: %.1fs", register)
    end
  end
end
