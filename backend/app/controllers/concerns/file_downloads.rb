# frozen_string_literal: true

# Sends generated files and records the download in the audit log.
module FileDownloads
  XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

  private

  def send_generated(data, filename:, type:, audit_action:, resource: nil, metadata: {})
    AuditLogger.log(action: audit_action, actor: current_user, resource:, metadata: metadata.merge(filename:))
    send_data data, filename:, type:, disposition: "attachment"
  end

  def requested_format = params[:format].to_s.presence || "json"
end
