# frozen_string_literal: true

module PayrollRuns
  # Opens the payroll run for a month. Runs are sequential within a
  # financial year because TDS depends on the approved months before it.
  class Create < ApplicationService
    def initialize(actor:, period:)
      @actor = actor
      @period = period.to_date.beginning_of_month
    end

    def call
      authorize!(@actor, PayrollRun, :create?, action: "payroll_run.create")
      rule_set = StatutoryRuleSet.active_for(@period)
      raise Invalid, "No active statutory rule set for FY #{India.financial_year(@period)}" unless rule_set
      raise Invalid, "A payroll run for #{@period.strftime('%B %Y')} already exists" if PayrollRun.exists?(period: @period)
      if PayrollRun.where("period > ?", @period).exists?
        raise Invalid, "A later month already has a payroll run; runs must be created in order"
      end
      if (open = PayrollRun.where("period < ?", @period).where.not(status: :approved).order(:period).first)
        raise Invalid, "Approve the #{open.label} run first"
      end

      run = PayrollRun.create!(period: @period, statutory_rule_set: rule_set, prepared_by: @actor, status: :draft)
      AuditLogger.log(action: "payroll_run.create", actor: @actor, resource: run,
                      metadata: { period: @period.to_s, statutory_rule_set_id: rule_set.id, rule_set_version: rule_set.version })
      run
    end
  end
end
