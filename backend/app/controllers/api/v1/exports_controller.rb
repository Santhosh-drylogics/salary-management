# frozen_string_literal: true

module Api
  module V1
    # Background-generated files. Each user sees only their own; another
    # user's id is a 404, an expired file is 410 Gone.
    class ExportsController < BaseController
      KINDS = %w[payroll_register_xlsx bulk_breakdown_xlsx bulk_breakdown_pdf].freeze

      def index
        records = policy_scope(ExportFile).with_attached_file.order(created_at: :desc).limit(50)
        authorize ExportFile
        render json: { data: records.map { |r| ExportFileSerializer.new(r).as_json } }
      end

      def show
        record = find
        authorize record
        render json: ExportFileSerializer.new(record).as_json
      end

      def create
        kind = params.require(:kind).to_s
        unless KINDS.include?(kind)
          skip_authorization # nothing to authorize: the request is malformed
          return render_error(:bad_request, "unknown export kind")
        end

        authorize kind.to_sym, :create?, policy_class: ExportFilePolicy
        export_params = params.fetch(:params, {}).permit(:payroll_run_id, :q, :department_id, :country_code).to_h
        if kind == "payroll_register_xlsx"
          run = policy_scope(PayrollRun).find(export_params.fetch("payroll_run_id") { raise ActionController::ParameterMissing, :payroll_run_id })
          authorize run, :export?
        end
        record = ExportFile.create!(kind:, params: export_params, requested_by: current_user, status: :pending)
        AuditLogger.log(action: "export.request", resource: record, metadata: { kind:, params: export_params })
        GenerateExportJob.perform_later(record.id)
        render json: ExportFileSerializer.new(record).as_json, status: :accepted
      end

      def download
        record = find
        authorize record
        return render_error(:gone, "This file has expired; generate it again") if record.expired?
        return render_error(:conflict, "The file isn't ready yet") unless record.completed? && record.file.attached?

        AuditLogger.log(action: "export.download", resource: record, metadata: { kind: record.kind, filename: record.file.filename.to_s })
        send_data record.file.download, filename: record.file.filename.to_s, type: record.file.content_type, disposition: "attachment"
      end

      def destroy
        record = find
        authorize record
        record.file.purge if record.file.attached?
        record.destroy!
        head :no_content
      end

      private

      def find = policy_scope(ExportFile).find(params[:id])
    end
  end
end
