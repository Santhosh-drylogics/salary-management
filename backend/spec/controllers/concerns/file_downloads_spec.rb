require "rails_helper"

RSpec.describe FileDownloads do
  controller(Api::V1::BaseController) do
    include FileDownloads

    def index = render(json: { format: requested_format })

    def show
      send_generated("file-bytes", filename: "report.xlsx", type: FileDownloads::XLSX, audit_action: "report.download",
                                   resource: Thread.current[:download_resource], metadata: { rows: 3 })
    end
  end

  let!(:user) { sign_in }

  before do
    permit_all!
    allow(AuditLogger).to receive(:log)
  end

  after { Thread.current[:download_resource] = nil }

  describe "#send_generated" do
    it "sends the data as an attachment with the given type" do
      get :show, params: { id: 1 }

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("file-bytes")
      expect(response.media_type).to eq(FileDownloads::XLSX)
      expect(response.headers["Content-Disposition"]).to start_with('attachment; filename="report.xlsx"')
    end

    it "audits the download with the filename merged into the metadata" do
      resource = build_stubbed(:employee)
      Thread.current[:download_resource] = resource

      get :show, params: { id: 1 }

      expect(AuditLogger).to have_received(:log).with(
        action: "report.download", actor: user, resource:, metadata: { rows: 3, filename: "report.xlsx" }
      )
    end
  end

  describe "#requested_format" do
    it "defaults to json" do
      get :index

      expect(json).to eq("format" => "json")
    end

    it "returns the format parameter" do
      get :index, params: { format: "xlsx" }

      expect(json).to eq("format" => "xlsx")
    end
  end
end
