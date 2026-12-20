# frozen_string_literal: true

module Api
  module V1
    class PayrollRunsController < BaseController
      include FileDownloads

      def index
        runs = policy_scope(PayrollRun).includes(:prepared_by, :approved_by, :statutory_rule_set).order(period: :desc)
        authorize PayrollRun
        render json: { data: runs.map { |r| PayrollRunSerializer.new(r, viewer: current_user).as_json } }
      end

      def show
        run = find_run
        authorize run
        render json: PayrollRunSerializer.new(run, viewer: current_user).as_json
      end

      def create
        authorize PayrollRun
        period = Date.iso8601("#{params.require(:period)}-01".first(10))
        run = PayrollRuns::Create.call(actor: current_user, period:)
        render json: PayrollRunSerializer.new(run, viewer: current_user).as_json, status: :created
      rescue Date::Error
        render_error(:bad_request, "period must look like 2026-04")
      end

      def destroy
        run = find_run
        authorize run
        PayrollRuns::Destroy.call(actor: current_user, run:)
        head :no_content
      end

      def compute
        run = find_run
        authorize run
        PayrollRuns::Compute.call(actor: current_user, run:)
        render json: PayrollRunSerializer.new(run.reload, viewer: current_user).as_json, status: :accepted
      end

      def approve
        run = find_run
        authorize run
        PayrollRuns::Approve.call(actor: current_user, run:)
        render json: PayrollRunSerializer.new(run, viewer: current_user).as_json
      end

      # Totals, department/country breakdown and variances for the entries
      # the viewer may see.
      def summary
        run = find_run
        authorize run, :show?
        render json: PayrollRuns::Summary.new(run, entries_for(run)).as_json
      end

      # Upload HR's spreadsheet figures for the month; get a comparison .xlsx back.
      def reconciliation
        run = find_run
        authorize run, :reconcile?
        file = params.require(:file)
        data = Exports::Reconciliation.xlsx(run:, entries: entries_for(run), file_path: file.path)
        send_generated(data, filename: "reconciliation-#{run.period.strftime('%Y-%m')}.xlsx", type: FileDownloads::XLSX,
                             audit_action: "payroll_run.reconcile", resource: run)
      rescue Zip::Error, ArgumentError => e
        render_error(:unprocessable_content, "Couldn't read the spreadsheet: #{e.message}")
      end

      private

      def find_run = policy_scope(PayrollRun).includes(:statutory_rule_set, :prepared_by, :approved_by).find(params[:id])

      def entries_for(run) = PayrollEntryPolicy::Scope.new(current_user, run.payroll_entries).resolve
    end
  end
end
