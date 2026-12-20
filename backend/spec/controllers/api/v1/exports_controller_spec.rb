require "rails_helper"

RSpec.describe Api::V1::ExportsController, type: :controller do
  let!(:user) { sign_in }
  let(:file) { double("attached file", attached?: true, download: "BYTES", filename: "register-2026-04.xlsx", content_type: FileDownloads::XLSX) }
  let(:record) do
    instance_double(ExportFile, id: 11, kind: "payroll_register_xlsx", expired?: false, completed?: true, file:)
  end
  let(:exports) { fake_relation([ record ], name: "exports", found: record) }

  before do
    permit_all!
    scope_returns(ExportFile, exports)
    allow(AuditLogger).to receive(:log)
    stub_serializer(ExportFileSerializer, record, { "id" => 11 })
  end

  describe "GET #index" do
    it "lists the viewer's 50 most recent exports" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ { "id" => 11 } ])
      expect(exports).to have_received(:with_attached_file)
      expect(exports).to have_received(:order).with(created_at: :desc)
      expect(exports).to have_received(:limit).with(50)
      expect(controller).to have_received(:authorize).with(ExportFile)
    end
  end

  describe "GET #show" do
    it "renders the export found in the viewer's scope" do
      get :show, params: { id: 11 }

      expect(json).to eq("id" => 11)
      expect(exports).to have_received(:find).with("11")
      expect(controller).to have_received(:authorize).with(record)
    end

    it "is a 404 for another user's export" do
      allow(exports).to receive(:find) { not_found! }

      get :show, params: { id: 12 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST #create" do
    before do
      allow(ExportFile).to receive(:create!).and_return(record)
      allow(GenerateExportJob).to receive(:perform_later)
    end

    it "queues a bulk export with the permitted filters and returns 202" do
      post :create, params: { kind: "bulk_breakdown_pdf", params: { q: "asha", department_id: "4", evil: "x" } }

      expect(response).to have_http_status(:accepted)
      expect(json).to eq("id" => 11)
      expect(controller).to have_received(:authorize)
        .with(:bulk_breakdown_pdf, :create?, policy_class: ExportFilePolicy)
      expect(ExportFile).to have_received(:create!).with(
        kind: "bulk_breakdown_pdf", params: { "q" => "asha", "department_id" => "4" }, requested_by: user, status: :pending
      )
      expect(AuditLogger).to have_received(:log).with(
        action: "export.request", resource: record, metadata: { kind: "bulk_breakdown_pdf", params: { "q" => "asha", "department_id" => "4" } }
      )
      expect(GenerateExportJob).to have_received(:perform_later).with(11)
    end

    it "accepts a request without filters" do
      post :create, params: { kind: "bulk_breakdown_xlsx" }

      expect(response).to have_http_status(:accepted)
      expect(ExportFile).to have_received(:create!).with(hash_including(params: {}))
    end

    context "with a payroll register" do
      let(:run) { instance_double(PayrollRun) }
      let(:runs) { fake_relation([ run ], name: "runs", found: run) }

      before { scope_returns(PayrollRun, runs) }

      it "checks the run is in scope and exportable" do
        post :create, params: { kind: "payroll_register_xlsx", params: { payroll_run_id: "3" } }

        expect(response).to have_http_status(:accepted)
        expect(runs).to have_received(:find).with("3")
        expect(controller).to have_received(:authorize).with(run, :export?)
      end

      it "is a 400 without a payroll run id" do
        post :create, params: { kind: "payroll_register_xlsx" }

        expect(response).to have_http_status(:bad_request)
        expect(json["error"]).to include("payroll_run_id")
        expect(ExportFile).not_to have_received(:create!)
      end
    end

    it "is a 400 for an unknown kind, before any authorization" do
      post :create, params: { kind: "everything_csv" }

      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "unknown export kind")
      expect(controller).not_to have_received(:authorize)
      expect(ExportFile).not_to have_received(:create!)
    end

    it "is a 400 without a kind" do
      post :create

      expect(response).to have_http_status(:bad_request)
    end

    it "is a 403 when the viewer may not request that export" do
      forbid!(query: "create?")

      post :create, params: { kind: "bulk_breakdown_xlsx" }

      expect(response).to have_http_status(:forbidden)
      expect(ExportFile).not_to have_received(:create!)
    end
  end

  describe "GET #download" do
    it "sends the file as an audited attachment" do
      get :download, params: { id: 11 }

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("BYTES")
      expect(response.media_type).to eq(FileDownloads::XLSX)
      expect(response.headers["Content-Disposition"]).to include('attachment; filename="register-2026-04.xlsx"')
      expect(AuditLogger).to have_received(:log).with(
        action: "export.download", resource: record, metadata: { kind: "payroll_register_xlsx", filename: "register-2026-04.xlsx" }
      )
    end

    it "is a 410 once the file has expired" do
      allow(record).to receive(:expired?).and_return(true)

      get :download, params: { id: 11 }

      expect(response).to have_http_status(:gone)
      expect(json).to eq("error" => "This file has expired; generate it again")
    end

    it "is a 409 while the export is still running" do
      allow(record).to receive(:completed?).and_return(false)

      get :download, params: { id: 11 }

      expect(response).to have_http_status(:conflict)
      expect(AuditLogger).not_to have_received(:log)
    end

    it "is a 409 when a completed export has no file" do
      allow(file).to receive(:attached?).and_return(false)

      get :download, params: { id: 11 }

      expect(response).to have_http_status(:conflict)
    end
  end

  describe "DELETE #destroy" do
    before do
      allow(record).to receive(:destroy!)
      allow(file).to receive(:purge)
    end

    it "purges the file and deletes the record" do
      delete :destroy, params: { id: 11 }

      expect(response).to have_http_status(:no_content)
      expect(file).to have_received(:purge)
      expect(record).to have_received(:destroy!)
    end

    it "deletes a record that never got a file" do
      allow(file).to receive(:attached?).and_return(false)

      delete :destroy, params: { id: 11 }

      expect(response).to have_http_status(:no_content)
      expect(file).not_to have_received(:purge)
      expect(record).to have_received(:destroy!)
    end
  end
end
