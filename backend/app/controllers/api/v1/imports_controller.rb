# frozen_string_literal: true

module Api
  module V1
    # One-time employee + compensation import from the app's .xlsx template.
    class ImportsController < BaseController
      include FileDownloads

      def template
        authorize :import, :template?
        send_generated(Imports::EmployeeImport.template, filename: "employee-import-template.xlsx", type: FileDownloads::XLSX,
                                                         audit_action: "import.template")
      end

      # POST /imports  file=<xlsx>  commit=true|false (default dry run)
      def create
        authorize :import, :create?
        file = params.require(:file)
        result = Imports::EmployeeImport.call(actor: current_user, file_path: file.path,
                                              commit: ActiveModel::Type::Boolean.new.cast(params[:commit]) == true)
        render json: result.as_json, status: result.committed ? :created : :ok
      rescue Zip::Error, ArgumentError, IOError => e
        render_error(:unprocessable_content, "Couldn't read the spreadsheet: #{e.message}")
      end
    end
  end
end
