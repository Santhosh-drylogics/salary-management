require "rails_helper"

RSpec.describe "app/domain purity" do
  it "never touches ActiveRecord or the database" do
    offenders = Dir[Rails.root.join("app/domain/**/*.rb")].select do |file|
      File.read(file).match?(/ActiveRecord|ApplicationRecord|\.find\(|\.where\(|\.pluck\(|connection/)
    end
    expect(offenders).to be_empty
  end

  it "computes a payslip without a single SQL query" do
    rules = PayrollFixtures.rules
    breakdown = Payroll::Breakdown.call(structure: PayrollFixtures.engine_structure, annual_ctc: 900_000, rules:)
    queries = 0
    counter = ->(*) { queries += 1 }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      Payroll::Calculator.call(Payroll::Calculator::Context.build(
        period: Date.new(2026, 4, 1), rules:,
        employee: { work_state: "KA", tax_regime: "old", pf_opted_out: false },
        segments: [ { from: Date.new(2026, 4, 1), to: nil, breakdown:, compensation_id: 1 } ]
      ))
    end
    expect(queries).to eq(0)
  end
end
