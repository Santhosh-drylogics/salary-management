# frozen_string_literal: true

class ExportFileSerializer
  def initialize(export) = @export = export

  def as_json(*)
    e = @export
    {
      id: e.id, kind: e.kind, status: e.status, params: e.params, row_count: e.row_count, error: e.error,
      filename: e.file.attached? ? e.file.filename.to_s : nil, byte_size: e.file.attached? ? e.file.byte_size : nil,
      created_at: e.created_at, completed_at: e.completed_at, expires_at: e.expires_at, expired: e.expired?
    }
  end
end
