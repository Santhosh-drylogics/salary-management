# A generated file (Excel/PDF/zip) produced by a background job and
# downloadable by the user who requested it until it expires.
class ExportFile < ApplicationRecord
  RETENTION = 7.days
  KINDS = %w[breakdown_xlsx breakdown_pdf bulk_breakdown_xlsx bulk_breakdown_pdf payroll_register_xlsx
             employee_csv import_template_xlsx].freeze

  belongs_to :requested_by, class_name: "User"
  has_one_attached :file

  enum :status, { pending: "pending", processing: "processing", completed: "completed", failed: "failed" }, validate: true

  validates :kind, inclusion: { in: KINDS }

  before_validation { self.expires_at ||= RETENTION.from_now }

  scope :expired, -> { where(expires_at: ..Time.current) }

  def expired? = expires_at <= Time.current

  def attach_content!(io:, filename:, content_type:, row_count: nil)
    file.attach(io:, filename:, content_type:)
    update!(status: :completed, row_count:, completed_at: Time.current)
  end
end
