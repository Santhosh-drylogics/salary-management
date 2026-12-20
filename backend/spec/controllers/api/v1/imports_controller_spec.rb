require "rails_helper"

RSpec.describe Api::V1::ImportsController, type: :controller do
  let!(:user) { sign_in }

  before do
    permit_all!
    allow(AuditLogger).to receive(:log)
  end

  describe "GET #template" do
    it "sends the audited .xlsx template" do
      allow(Imports::EmployeeImport).to receive(:template).and_return("TEMPLATE")

      get :template

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("TEMPLATE")
      expect(response.media_type).to eq(FileDownloads::XLSX)
      expect(response.headers["Content-Disposition"]).to include('attachment; filename="employee-import-template.xlsx"')
      expect(controller).to have_received(:authorize).with(:import, :template?)
      expect(AuditLogger).to have_received(:log).with(
        action: "import.template", actor: user, resource: nil, metadata: { filename: "employee-import-template.xlsx" }
      )
    end

    it "is a 403 for a viewer without import rights" do
      forbid!(query: "template?")

      get :template

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST #create" do
    let(:upload) { uploaded_spreadsheet }

    def result(committed:)
      Imports::EmployeeImport::Result.new(rows: 3, created: committed ? 3 : 0, errors: [], committed:)
    end

    it "dry-runs by default and returns 200" do
      allow(Imports::EmployeeImport).to receive(:call).and_return(result(committed: false))

      post :create, params: { file: upload }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("rows" => 3, "created" => 0, "committed" => false, "errors" => [])
      expect(controller).to have_received(:authorize).with(:import, :create?)
      expect(Imports::EmployeeImport).to have_received(:call).with(actor: user, file_path: controller.params[:file].path, commit: false)
    end

    it "commits when asked and returns 201" do
      allow(Imports::EmployeeImport).to receive(:call).and_return(result(committed: true))

      post :create, params: { file: upload, commit: "true" }

      expect(response).to have_http_status(:created)
      expect(Imports::EmployeeImport).to have_received(:call).with(hash_including(commit: true))
    end

    it "stays a 200 when a requested commit was refused for row errors" do
      allow(Imports::EmployeeImport).to receive(:call).and_return(result(committed: false))

      post :create, params: { file: upload, commit: "1" }

      expect(response).to have_http_status(:ok)
      expect(Imports::EmployeeImport).to have_received(:call).with(hash_including(commit: true))
    end

    it "is a 400 without a file" do
      post :create

      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to include("file")
    end

    [ Zip::Error, ArgumentError, IOError ].each do |error|
      it "is a 422 when the spreadsheet can't be read (#{error})" do
        allow(Imports::EmployeeImport).to receive(:call).and_raise(error, "bad zip")

        post :create, params: { file: upload }

        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq("error" => "Couldn't read the spreadsheet: bad zip")
      end
    end
  end
end
