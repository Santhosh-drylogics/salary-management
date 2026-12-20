# frozen_string_literal: true

module PayrollRuns
  # LOP days and one-off items for one employee in a run.
  class SaveInput < ApplicationService
    def initialize(actor:, run:, employee:, attributes:)
      @actor = actor
      @run = run
      @employee = employee
      @attributes = attributes.to_h.deep_stringify_keys.slice("lop_days", "items")
    end

    def call
      input = PayrollInput.find_by(payroll_run: @run, employee: @employee) || PayrollInput.new(payroll_run: @run, employee: @employee)
      authorize!(@actor, input, :update?, action: "payroll_input.save")
      before = input.slice(:lop_days, :items).transform_values(&:as_json)
      input.assign_attributes(lop_days: @attributes.fetch("lop_days", input.lop_days),
                              items: normalize_items(@attributes.fetch("items", input.items)), updated_by: @actor)
      PayrollInput.transaction do
        input.save!
        @run.update!(needs_recompute: true) if @run.computed? || @run.failed?
        AuditLogger.log(action: "payroll_input.save", actor: @actor, resource: input,
                        metadata: { payroll_run_id: @run.id, employee_id: @employee.id, before:,
                                    after: input.slice(:lop_days, :items).transform_values(&:as_json) })
      end
      input
    end

    private

    def normalize_items(items)
      Array(items).map do |i|
        i = i.to_h.stringify_keys
        { "label" => i["label"].to_s.strip, "kind" => i["kind"].to_s, "amount" => i["amount"].to_s.strip,
          "taxable" => ActiveModel::Type::Boolean.new.cast(i.fetch("taxable", true)) != false }
      end
    end
  end
end
