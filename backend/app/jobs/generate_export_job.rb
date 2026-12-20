# frozen_string_literal: true

# Builds a requested export file in the background, with the requester's
# own permissions and access scope (so a scoped user only ever gets their
# own employees).
class GenerateExportJob < ApplicationJob
  queue_as :exports

  def perform(export_file_id)
    export = ExportFile.find_by(id: export_file_id)
    return unless export&.pending?

    export.update!(status: :processing)
    user = export.requested_by
    Current.user = user
    data, filename, content_type, rows = build(export, user)
    export.attach_content!(io: StringIO.new(data), filename:, content_type:, row_count: rows)
    AuditLogger.log(action: "export.generate", actor: user, resource: export, metadata: { kind: export.kind, rows: })
  rescue StandardError => e
    export&.update_columns(status: "failed", error: e.message.truncate(500), updated_at: Time.current)
    raise unless e.is_a?(Payroll::Error) || e.is_a?(ApplicationService::Invalid) || e.is_a?(Pundit::NotAuthorizedError)
  ensure
    Current.reset
  end

  private

  def build(export, user)
    params = export.params.symbolize_keys
    case export.kind
    when "payroll_register_xlsx"
      run = PayrollRun.find(params.fetch(:payroll_run_id))
      raise Pundit::NotAuthorizedError, "You are not allowed to export this payroll run" unless PayrollRunPolicy.new(user, run).export?

      entries = PayrollEntryPolicy::Scope.new(user, run.payroll_entries).resolve
      register = Exports::PayrollRegister.new(run, entries)
      data = register.xlsx
      [ data, "payroll-register-#{run.period.strftime('%Y-%m')}.xlsx", Mime[:xlsx].to_s, register.row_count ]
    when "bulk_breakdown_xlsx", "bulk_breakdown_pdf"
      raise Pundit::NotAuthorizedError, "You are not allowed to export salary breakdowns" unless user.permission?("salaries.read")

      employees = EmployeePolicy::Scope.new(user, Employee).resolve.search(params[:q])
      employees = employees.where(department_id: params[:department_id]) if params[:department_id].present?
      employees = employees.where(country_code: params[:country_code]) if params[:country_code].present?
      employees = employees.where(active: true)
      result = Exports::BulkBreakdown.call(employees:, format: export.kind.end_with?("pdf") ? "pdf" : "xlsx")
      [ result.data, result.filename, result.content_type, result.row_count ]
    else
      raise ArgumentError, "unknown export kind #{export.kind}"
    end
  end
end
