require "rails_helper"

RSpec.describe Api::V1::PayrollRunsController, type: :controller do
  let!(:user) { sign_in }
  let(:run_entries) { double("run.payroll_entries") }
  let(:run) { instance_double(PayrollRun, id: 3, period: Date.new(2026, 4, 1), payroll_entries: run_entries) }
  let(:runs) { fake_relation([ run ], name: "runs", found: run) }

  before do
    permit_all!
    scope_returns(PayrollRun, runs)
    stub_serializer(PayrollRunSerializer, run, { "id" => 3 }, viewer: user)
  end

  describe "GET #index" do
    it "lists the runs in scope, newest period first" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ { "id" => 3 } ])
      expect(runs).to have_received(:includes).with(:prepared_by, :approved_by, :statutory_rule_set)
      expect(runs).to have_received(:order).with(period: :desc)
      expect(controller).to have_received(:authorize).with(PayrollRun)
    end
  end

  describe "GET #show" do
    it "renders the run" do
      get :show, params: { id: 3 }

      expect(json).to eq("id" => 3)
      expect(runs).to have_received(:includes).with(:statutory_rule_set, :prepared_by, :approved_by)
      expect(runs).to have_received(:find).with("3")
      expect(controller).to have_received(:authorize).with(run)
    end

    it "is a 404 for a run out of scope" do
      allow(runs).to receive(:find) { not_found! }

      get :show, params: { id: 3 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST #create" do
    before { allow(PayrollRuns::Create).to receive(:call).and_return(run) }

    it "creates a run for the first of the given month" do
      post :create, params: { period: "2026-04" }

      expect(response).to have_http_status(:created)
      expect(json).to eq("id" => 3)
      expect(controller).to have_received(:authorize).with(PayrollRun)
      expect(PayrollRuns::Create).to have_received(:call).with(actor: user, period: Date.new(2026, 4, 1))
    end

    it "accepts a full date" do
      post :create, params: { period: "2026-05-17" }

      expect(PayrollRuns::Create).to have_received(:call).with(actor: user, period: Date.new(2026, 5, 17))
    end

    it "is a 400 for a period that isn't a month" do
      post :create, params: { period: "April" }

      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "period must look like 2026-04")
      expect(PayrollRuns::Create).not_to have_received(:call)
    end

    it "is a 400 without a period" do
      post :create

      expect(response).to have_http_status(:bad_request)
    end

    it "is a 422 when the service rejects the run" do
      allow(PayrollRuns::Create).to receive(:call).and_raise(ApplicationService::Invalid, "a run for 2026-04 exists")

      post :create, params: { period: "2026-04" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "a run for 2026-04 exists")
    end
  end

  describe "DELETE #destroy" do
    it "deletes through the service" do
      allow(PayrollRuns::Destroy).to receive(:call)

      delete :destroy, params: { id: 3 }

      expect(response).to have_http_status(:no_content)
      expect(PayrollRuns::Destroy).to have_received(:call).with(actor: user, run:)
    end

    it "is a 403 when the database refuses to touch an approved run" do
      allow(PayrollRuns::Destroy).to receive(:call)
        .and_raise(ActiveRecord::StatementInvalid, "PG::RaiseException: payroll run 3 is approved and locked")

      delete :destroy, params: { id: 3 }

      expect(response).to have_http_status(:forbidden)
      expect(json).to eq("error" => "This payroll run is approved and locked")
    end
  end

  describe "POST #compute" do
    it "computes through the service and renders the reloaded run with 202" do
      allow(PayrollRuns::Compute).to receive(:call)
      allow(run).to receive(:reload).and_return(run)

      post :compute, params: { id: 3 }

      expect(response).to have_http_status(:accepted)
      expect(json).to eq("id" => 3)
      expect(PayrollRuns::Compute).to have_received(:call).with(actor: user, run:).ordered
      expect(run).to have_received(:reload).ordered
    end

    it "is a 422 when the engine fails" do
      allow(PayrollRuns::Compute).to receive(:call).and_raise(Payroll::Error, "no active rule set")

      post :compute, params: { id: 3 }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "no active rule set")
    end
  end

  describe "POST #approve" do
    it "approves through the service" do
      allow(PayrollRuns::Approve).to receive(:call)

      post :approve, params: { id: 3 }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => 3)
      expect(PayrollRuns::Approve).to have_received(:call).with(actor: user, run:)
    end

    it "is a 403 for someone who may not approve" do
      forbid!(query: "approve?")

      post :approve, params: { id: 3 }

      expect(response).to have_http_status(:forbidden)
      expect(AuditLogger).to have_received(:denied)
        .with(hash_including(action: "payroll_runs.approve", metadata: hash_including(query: "approve?")))
    end
  end

  context "with the viewer's visible entries" do
    let(:visible) { double("visible entries") }

    before do
      allow(PayrollEntryPolicy::Scope).to receive(:new).with(user, run_entries)
                                                       .and_return(instance_double(PayrollEntryPolicy::Scope, resolve: visible))
    end

    describe "GET #summary" do
      it "summarises only the entries the viewer may see" do
        summary = instance_double(PayrollRuns::Summary, as_json: { "totals" => { "net" => "10" } })
        allow(PayrollRuns::Summary).to receive(:new).with(run, visible).and_return(summary)

        get :summary, params: { id: 3 }

        expect(response).to have_http_status(:ok)
        expect(json).to eq("totals" => { "net" => "10" })
        expect(controller).to have_received(:authorize).with(run, :show?)
      end
    end

    describe "POST #reconciliation" do
      let(:upload) { uploaded_spreadsheet }

      before { allow(AuditLogger).to receive(:log) }

      it "returns the comparison workbook as an audited download" do
        allow(Exports::Reconciliation).to receive(:xlsx).and_return("RECON")

        post :reconciliation, params: { id: 3, file: upload }

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq("RECON")
        expect(response.media_type).to eq(FileDownloads::XLSX)
        expect(response.headers["Content-Disposition"]).to include('filename="reconciliation-2026-04.xlsx"')
        expect(controller).to have_received(:authorize).with(run, :reconcile?)
        expect(Exports::Reconciliation).to have_received(:xlsx)
          .with(run:, entries: visible, file_path: controller.params[:file].path)
        expect(AuditLogger).to have_received(:log).with(
          action: "payroll_run.reconcile", actor: user, resource: run, metadata: { filename: "reconciliation-2026-04.xlsx" }
        )
      end

      it "is a 400 without a file" do
        post :reconciliation, params: { id: 3 }

        expect(response).to have_http_status(:bad_request)
      end

      [ Zip::Error, ArgumentError ].each do |error|
        it "is a 422 when the upload can't be read (#{error})" do
          allow(Exports::Reconciliation).to receive(:xlsx).and_raise(error, "not a zip")

          post :reconciliation, params: { id: 3, file: upload }

          expect(response).to have_http_status(:unprocessable_content)
          expect(json).to eq("error" => "Couldn't read the spreadsheet: not a zip")
          expect(AuditLogger).not_to have_received(:log)
        end
      end
    end
  end
end
