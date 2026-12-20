require "rails_helper"

RSpec.describe Api::V1::PayrollEntriesController, type: :controller do
  let!(:user) { sign_in }
  let(:employee) { build_stubbed(:employee, employee_code: "E/007") }
  let(:run) { instance_double(PayrollRun, period: Date.new(2026, 4, 1)) }
  let(:entry) { instance_double(PayrollEntry, employee:, payroll_run: run) }
  let(:runs) { fake_relation([ run ], name: "runs", found: run) }
  let(:entries) { fake_relation([ entry ], name: "entries", count: 30, found: entry) }

  before do
    permit_all!
    scope_returns(PayrollRun, runs)
    scope_returns(PayrollEntry, entries)
  end

  describe "GET #index" do
    before { stub_serializer(PayrollEntrySerializer, entry, { "id" => 1 }) }

    it "renders the run's visible entries, errors first, paginated" do
      get :index, params: { payroll_run_id: 5 }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ { "id" => 1 } ], "meta" => { "page" => 1, "per_page" => 25, "total" => 30 })
      expect(runs).to have_received(:find).with("5")
      expect(entries).to have_received(:where).with(payroll_run: run)
      expect(entries).to have_received(:where).once
      expect(entries).not_to have_received(:merge)
      expect(entries).to have_received(:order).with("payroll_entries.status DESC, employees.employee_code")
      expect(controller).to have_received(:authorize).with(PayrollEntry)
    end

    it "filters by status, search and department, and clamps the page size" do
      search = double("employee search")
      allow(Employee).to receive(:search).with("asha").and_return(search)

      get :index, params: { payroll_run_id: 5, status: "error", q: "asha", department_id: "2", page: "2", per_page: "500" }

      expect(entries).to have_received(:where).with(status: "error")
      expect(entries).to have_received(:merge).with(search)
      expect(entries).to have_received(:where).with(employees: { department_id: "2" })
      expect(entries).to have_received(:offset).with(100)
      expect(entries).to have_received(:limit).with(100)
      expect(json["meta"]).to include("page" => 2, "per_page" => 100)
    end

    it "ignores an unknown status and a page below 1" do
      get :index, params: { payroll_run_id: 5, status: "deleted", page: "-4", per_page: "0" }

      expect(entries).not_to have_received(:where).with(status: "deleted")
      expect(json["meta"]).to include("page" => 1, "per_page" => 1)
    end

    it "is a 404 when the run is out of scope" do
      allow(runs).to receive(:find) { not_found! }

      get :index, params: { payroll_run_id: 5 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET #show" do
    it "renders the entry in detail" do
      stub_serializer(PayrollEntrySerializer, entry, { "id" => 1, "lines" => [] }, detail: true)

      get :show, params: { id: 9 }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => 1, "lines" => [])
      expect(entries).to have_received(:find).with("9")
      expect(controller).to have_received(:authorize).with(entry)
    end

    it "is a 403 when the policy refuses" do
      forbid!

      get :show, params: { id: 9 }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "GET #payslip" do
    it "sends the audited payslip PDF" do
      allow(AuditLogger).to receive(:log)
      allow(Exports::BreakdownPdf).to receive(:payslip).with(entry).and_return("%PDF-payslip")

      get :payslip, params: { id: 9 }

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("%PDF-payslip")
      expect(response.media_type).to eq("application/pdf")
      expect(response.headers["Content-Disposition"]).to include('filename="payslip-E-007-2026-04.pdf"')
      expect(AuditLogger).to have_received(:log).with(
        action: "payslip.download", actor: user, resource: entry, metadata: { filename: "payslip-E-007-2026-04.pdf" }
      )
    end
  end
end
