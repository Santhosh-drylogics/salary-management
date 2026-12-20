# frozen_string_literal: true

module Api
  module V1
    class PayrollEntriesController < BaseController
      include FileDownloads

      MAX_PER_PAGE = 100

      def index
        run = policy_scope(PayrollRun).find(params[:payroll_run_id])
        entries = policy_scope(PayrollEntry).where(payroll_run: run).joins(:employee).includes(employee: :department)
        authorize PayrollEntry
        entries = entries.where(status: params[:status]) if %w[ok error].include?(params[:status])
        entries = entries.merge(Employee.search(params[:q])) if params[:q].present?
        entries = entries.where(employees: { department_id: params[:department_id] }) if params[:department_id].present?
        page = [ params.fetch(:page, 1).to_i, 1 ].max
        per_page = params.fetch(:per_page, 25).to_i.clamp(1, MAX_PER_PAGE)
        total = entries.count
        records = entries.order("payroll_entries.status DESC, employees.employee_code").offset((page - 1) * per_page).limit(per_page)
        render json: { data: records.map { |e| PayrollEntrySerializer.new(e).as_json }, meta: { page:, per_page:, total: } }
      end

      def show
        entry = find_entry
        authorize entry
        render json: PayrollEntrySerializer.new(entry, detail: true).as_json
      end

      # Payslip PDF (approved runs only).
      def payslip
        entry = find_entry
        authorize entry
        send_generated(Exports::BreakdownPdf.payslip(entry),
                       filename: "payslip-#{Exports::Formats.filename(entry.employee.employee_code)}-#{entry.payroll_run.period.strftime('%Y-%m')}.pdf",
                       type: "application/pdf", audit_action: "payslip.download", resource: entry)
      end

      private

      def find_entry
        policy_scope(PayrollEntry).includes(:payroll_line_items, :payroll_run, employee: %i[department designation]).find(params[:id])
      end
    end
  end
end
