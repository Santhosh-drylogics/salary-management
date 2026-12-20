require "rails_helper"

RSpec.describe GenerateExportJob do
  let(:user) { stub_user(:finance_manager) }
  let(:kind) { "payroll_register_xlsx" }
  let(:params) { { "payroll_run_id" => 2 } }
  let(:export) { ExportFile.new(id: 5, kind:, status: "pending", params:, requested_by: user) }
  let(:attached) { {} }

  before do
    allow(ExportFile).to receive(:find_by).with(id: 5).and_return(export)
    allow(export).to receive(:update!)
    allow(export).to receive(:update_columns)
    allow(export).to receive(:attach_content!) do |io:, **rest|
      attached.merge!(rest, data: io.read, current_user: Current.user)
    end
    allow(AuditLogger).to receive(:log)
  end

  it "runs on the exports queue" do
    expect(described_class.new.queue_name).to eq("exports")
  end

  it "ignores missing exports" do
    allow(ExportFile).to receive(:find_by).with(id: 5).and_return(nil)
    expect { described_class.perform_now(5) }.not_to raise_error
    expect(AuditLogger).not_to have_received(:log)
  end

  it "ignores exports that are not pending (idempotent re-delivery)" do
    export.status = "completed"
    described_class.perform_now(5)
    expect(export).not_to have_received(:update!)
    expect(export).not_to have_received(:attach_content!)
  end

  describe "payroll register" do
    let(:run) { PayrollRun.new(id: 2, period: Date.new(2026, 4, 1)) }
    let(:register) { instance_double(Exports::PayrollRegister, xlsx: "xlsx-bytes", row_count: 5) }

    before do
      allow(PayrollRun).to receive(:find).with(2).and_return(run)
      allow(Exports::PayrollRegister).to receive(:new).and_return(register)
    end

    it "builds the register as the requester, attaches it and audits" do
      described_class.perform_now(5)

      expect(export).to have_received(:update!).with(status: :processing)
      expect(attached).to eq(data: "xlsx-bytes", filename: "payroll-register-2026-04.xlsx",
                             content_type: Mime[:xlsx].to_s, row_count: 5, current_user: user)
      expect(AuditLogger).to have_received(:log)
        .with(action: "export.generate", actor: user, resource: export, metadata: { kind:, rows: 5 })
      expect(Current.user).to be_nil
    end

    it "limits a scoped requester to entries of employees in their scope" do
      scoped = stub_user(:department_head, departments: [ 42 ])
      export.requested_by = scoped
      described_class.perform_now(5)

      expect(Exports::PayrollRegister).to have_received(:new) do |given_run, entries|
        expect(given_run).to be(run)
        expect(entries.to_sql).to include('"payroll_entries"."payroll_run_id" = 2').and include('"department_id" = 42')
      end
    end

    it "fails the export without raising when the requester may not export payroll" do
      export.requested_by = stub_user(permissions: %w[salaries.read])
      expect { described_class.perform_now(5) }.not_to raise_error

      expect(export).to have_received(:update_columns).with(hash_including(status: "failed", error: "You are not allowed to export this payroll run"))
      expect(export).not_to have_received(:attach_content!)
      expect(Current.user).to be_nil
    end
  end

  describe "bulk breakdowns" do
    let(:kind) { "bulk_breakdown_pdf" }
    let(:params) { { "q" => "asha", "department_id" => 7, "country_code" => "IN" } }
    let(:result) do
      Exports::BulkBreakdown::Result.new(data: "zip", filename: "salary-breakdowns.zip", content_type: "application/zip",
                                         row_count: 3)
    end

    before { allow(Exports::BulkBreakdown).to receive(:call).and_return(result) }

    it "exports active, filtered employees within the requester's scope as PDF" do
      described_class.perform_now(5)

      expect(Exports::BulkBreakdown).to have_received(:call) do |employees:, format:|
        expect(format).to eq("pdf")
        expect(employees.to_sql).to include("ILIKE '%asha%'", '"employees"."department_id" = 7',
                                            %("employees"."country_code" = 'IN'), '"employees"."active" = TRUE')
      end
      expect(attached).to include(data: "zip", filename: "salary-breakdowns.zip", content_type: "application/zip", row_count: 3)
    end

    context "as XLSX without filters" do
      let(:kind) { "bulk_breakdown_xlsx" }
      let(:params) { {} }

      it "exports every active employee in scope" do
        described_class.perform_now(5)

        expect(Exports::BulkBreakdown).to have_received(:call) do |employees:, format:|
          expect(format).to eq("xlsx")
          expect(employees.to_sql).not_to include("department_id", "country_code", "ILIKE")
        end
      end
    end

    it "fails the export without raising when the requester cannot read salaries" do
      export.requested_by = stub_user(permissions: %w[employees.read])
      described_class.perform_now(5)
      expect(export).to have_received(:update_columns).with(hash_including(status: "failed"))
      expect(Exports::BulkBreakdown).not_to have_received(:call)
    end

    it "swallows validation and payroll errors after recording them" do
      [ ApplicationService::Invalid.new("nothing to export"), Payroll::Error.new("bad structure") ].each do |error|
        allow(Exports::BulkBreakdown).to receive(:call).and_raise(error)
        expect { described_class.perform_now(5) }.not_to raise_error
        expect(export).to have_received(:update_columns).with(hash_including(status: "failed", error: error.message))
      end
    end

    it "truncates long error messages" do
      allow(Exports::BulkBreakdown).to receive(:call).and_raise(ApplicationService::Invalid, "x" * 600)
      described_class.perform_now(5)
      expect(export).to have_received(:update_columns).with(hash_including(error: satisfy { |e| e.length == 500 }))
    end
  end

  it "fails and re-raises for an unknown kind" do
    export.kind = "employee_csv"
    freeze_time do
      expect { described_class.perform_now(5) }.to raise_error(ArgumentError, "unknown export kind employee_csv")
      expect(export).to have_received(:update_columns)
        .with(status: "failed", error: "unknown export kind employee_csv", updated_at: Time.current)
    end
    expect(Current.user).to be_nil
  end

  it "re-raises unexpected errors even before the export is loaded" do
    allow(ExportFile).to receive(:find_by).and_raise(ActiveRecord::ConnectionNotEstablished)
    expect { described_class.perform_now(5) }.to raise_error(ActiveRecord::ConnectionNotEstablished)
  end
end
