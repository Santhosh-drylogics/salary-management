require "rails_helper"

RSpec.describe ExportFileSerializer do
  let(:created_at) { Time.zone.parse("2026-05-01 09:00") }
  let(:export) do
    ExportFile.new(id: 5, kind: "payroll_register_xlsx", status: "completed", params: { "payroll_run_id" => 2 },
                   row_count: 12, error: nil, created_at:, completed_at: created_at + 1.minute,
                   expires_at: created_at + ExportFile::RETENTION)
  end

  around { |example| travel_to(created_at + 1.day) { example.run } }

  it "describes a completed file with its attachment" do
    file = double(attached?: true, filename: ActiveStorage::Filename.new("payroll-register-2026-04.xlsx"), byte_size: 2048)
    allow(export).to receive(:file).and_return(file)

    expect(described_class.new(export).as_json).to eq(
      id: 5, kind: "payroll_register_xlsx", status: "completed", params: { "payroll_run_id" => 2 }, row_count: 12,
      error: nil, filename: "payroll-register-2026-04.xlsx", byte_size: 2048, created_at:,
      completed_at: created_at + 1.minute, expires_at: created_at + 7.days, expired: false
    )
  end

  it "reports no filename or size before the file exists, and flags expiry" do
    allow(export).to receive(:file).and_return(double(attached?: false))
    export.assign_attributes(status: "failed", error: "boom", expires_at: created_at)

    expect(described_class.new(export).as_json)
      .to include(status: "failed", error: "boom", filename: nil, byte_size: nil, expired: true)
  end
end
