require "rails_helper"

RSpec.describe ComputePayrollBatchJob do
  let(:rule_set) { StatutoryRuleSet.new(id: 4, version: 3) }
  let(:run) do
    PayrollRun.new(id: 11, status: "computing", period: Date.new(2026, 4, 1), statutory_rule_set: rule_set,
                   total_employees: 3, computed_count: 0, error_count: 0)
  end

  it "runs on the payroll queue" do
    expect(described_class.new.queue_name).to eq("payroll")
  end

  describe "#perform" do
    let(:ok_employee) { stub_employee(employee_code: "E00001", first_name: "Ok", last_name: "One", work_state: "KA") }
    let(:missing) { stub_employee }
    let(:broken) { stub_employee }
    let(:context) { instance_double(Payroll::Calculator::Context, arrears: [ { entry_id: 5, compensation_id: 6, label: "Arrears", amount: BigDecimal("100") } ]) }
    let(:bad_context) { instance_double(Payroll::Calculator::Context, arrears: nil) }
    let(:line) do
      Payroll::Line.new(code: "BASIC", name: "Basic", kind: "earning", amount: BigDecimal("20000"), taxable: true,
                        display_order: 10, pf_wage: true, esi_wage: true, prorate_on_lop: true)
    end
    let(:result) do
      Payroll::Calculator::Result.new(lines: [ line ], gross: BigDecimal("20000"), total_deductions: BigDecimal("1800"),
                                      net_pay: BigDecimal("18200"), employer_cost: BigDecimal("21800"),
                                      paid_days: BigDecimal("30"), lop_days: BigDecimal("0"), trace: [ "t" ],
                                      snapshot: { paid_ratio: "1.0" })
    end
    let(:pairs) { [ [ ok_employee, context ], [ missing, Payroll::Error.new("no compensation") ], [ broken, bad_context ] ] }
    let(:ids) { pairs.map { |employee, _| employee.id } }
    let(:old_entries) { double("old entries", delete_all: 1) }
    let(:counters) { double("run counters", update_counters: 1) }

    before do
      allow(PayrollRun).to receive(:includes).with(:statutory_rule_set).and_return(double(find: run))
      allow(PayrollRun).to receive(:transaction).and_yield
      allow(run).to receive_messages(payroll_entries: double(where: old_entries), reload: run)
      loader = instance_double(PayrollRuns::ContextLoader)
      allow(loader).to receive(:each) { |_ids, &block| pairs.each { |pair| block.call(*pair) } }
      allow(PayrollRuns::ContextLoader).to receive(:new).with(run).and_return(loader)
      allow(Payroll::Calculator).to receive(:call).with(context).and_return(result)
      allow(Payroll::Calculator).to receive(:call).with(bad_context).and_raise(Payroll::Error, "structure mismatch")
      allow(PayrollEntry).to receive(:insert_all!) do |rows, **|
        double(rows: rows.each_with_index.map { |row, i| [ 100 + i, row[:employee_id] ] })
      end
      allow(PayrollLineItem).to receive(:insert_all!)
      allow(PayrollRun).to receive(:where).with(id: 11).and_return(counters)
      allow(described_class).to receive(:finalize)
    end

    it "skips runs that are no longer computing" do
      run.status = "failed"
      described_class.perform_now(11, ids)
      expect(PayrollRuns::ContextLoader).not_to have_received(:new)
      expect(PayrollEntry).not_to have_received(:insert_all!)
    end

    it "replaces the batch's entries, recording per-employee errors without failing the batch" do
      travel_to(Time.zone.parse("2026-04-28 12:00")) { described_class.perform_now(11, ids) }

      expect(run.payroll_entries).to have_received(:where).with(employee_id: ids)
      expect(old_entries).to have_received(:delete_all)
      expect(PayrollEntry).to have_received(:insert_all!) do |rows, returning:|
        expect(returning).to eq(%i[id employee_id])
        expect(rows.map { |r| [ r[:employee_id], r[:status], r[:error] ] })
          .to eq([ [ ok_employee.id, "ok", nil ], [ missing.id, "error", "no compensation" ],
                   [ broken.id, "error", "structure mismatch" ] ])
        expect(rows.first).to include(payroll_run_id: 11, gross: result.gross, net_pay: result.net_pay, paid_days: result.paid_days,
                                      total_deductions: result.total_deductions, employer_cost: result.employer_cost,
                                      trace: [ "t" ], created_at: Time.zone.parse("2026-04-28 12:00"))
        expect(rows.first[:snapshot]).to include(
          paid_ratio: "1.0", statutory_rule_set_id: 4, rule_set_version: 3,
          employee: include(code: "E00001", name: "Ok One", work_state: "KA"),
          arrears: [ { entry_id: 5, compensation_id: 6, label: "Arrears", amount: "100.0" } ]
        )
        expect(rows.last).to include(gross: 0, net_pay: 0, snapshot: {}, trace: [])
      end
    end

    it "writes line items for successful entries only, linked to their entry ids" do
      described_class.perform_now(11, ids)

      expect(PayrollLineItem).to have_received(:insert_all!).with(
        [ { component_code: "BASIC", name: "Basic", kind: "earning", amount: BigDecimal("20000"), taxable: true,
            display_order: 10, payroll_entry_id: 100 } ]
      )
    end

    it "updates the progress counters and tries to finalize the run" do
      described_class.perform_now(11, ids)

      expect(counters).to have_received(:update_counters).with(computed_count: 1, error_count: 2)
      expect(described_class).to have_received(:finalize).with(run)
    end

    it "writes no line items when every employee failed" do
      pairs.shift
      described_class.perform_now(11, ids)
      expect(PayrollLineItem).not_to have_received(:insert_all!)
      expect(counters).to have_received(:update_counters).with(computed_count: 0, error_count: 2)
    end

    it "inserts nothing for an empty batch" do
      pairs.clear
      described_class.perform_now(11, [])
      expect(PayrollEntry).not_to have_received(:insert_all!)
      expect(counters).to have_received(:update_counters).with(computed_count: 0, error_count: 0)
    end

    it "marks the run failed and re-raises on an unexpected error" do
      allow(PayrollEntry).to receive(:insert_all!).and_raise(ActiveRecord::StatementInvalid, "boom")
      failing = double("computing runs", update_all: 1)
      allow(PayrollRun).to receive(:where).with(id: 11, status: "computing").and_return(failing)

      expect { described_class.perform_now(11, ids) }.to raise_error(ActiveRecord::StatementInvalid)
      expect(failing).to have_received(:update_all).with(hash_including(status: "failed", totals: { error: "boom" }))
      expect(described_class).not_to have_received(:finalize)
    end
  end

  describe ".finalize" do
    let(:ok_entries) { double("ok entries", pick: [ BigDecimal("300"), BigDecimal("30"), BigDecimal("270"), BigDecimal("330") ]) }

    before do
      allow(PayrollRun).to receive(:transaction).and_yield
      allow(run).to receive_messages(lock!: run, update!: true, payroll_entries: double(where: ok_entries))
    end

    it "stores totals and marks the run computed once every employee is accounted for" do
      run.assign_attributes(computed_count: 2, error_count: 1)

      freeze_time do
        described_class.finalize(run)
        expect(run).to have_received(:lock!)
        expect(run.payroll_entries).to have_received(:where).with(status: "ok")
        expect(run).to have_received(:update!).with(
          status: :computed, computed_at: Time.current,
          totals: { gross: "300.0", deductions: "30.0", net_pay: "270.0", employer_cost: "330.0" }
        )
      end
    end

    it "waits while batches are still outstanding" do
      run.assign_attributes(computed_count: 1, error_count: 1)
      described_class.finalize(run)
      expect(run).not_to have_received(:update!)
    end

    it "does nothing if the run is no longer computing" do
      run.assign_attributes(status: "failed", computed_count: 3)
      described_class.finalize(run)
      expect(run).not_to have_received(:update!)
    end
  end
end
