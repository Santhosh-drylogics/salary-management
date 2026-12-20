require "rails_helper"

RSpec.describe ExportFile do
  let(:user) { create(:user) }

  def export(**attrs) = described_class.create!(kind: "employee_csv", requested_by: user, **attrs)

  it { is_expected.to belong_to(:requested_by).class_name("User") }
  it { is_expected.to validate_inclusion_of(:kind).in_array(described_class::KINDS) }

  it "accepts only known statuses" do
    expect(described_class.new(kind: "employee_csv", requested_by: user, status: "lost")).not_to be_valid
  end

  it "expires after seven days unless told otherwise" do
    freeze_time do
      expect(export.expires_at).to eq(7.days.from_now)
      expect(export(expires_at: 1.day.from_now).expires_at).to eq(1.day.from_now)
    end
  end

  it "knows when it has expired" do
    expiry = Time.zone.local(2026, 5, 1, 12)
    file = export(expires_at: expiry)
    travel_to(expiry - 1.second) do
      expect(file).not_to be_expired
      expect(described_class.expired).to be_empty
    end
    travel_to(expiry) do
      expect(file).to be_expired
      expect(described_class.expired).to contain_exactly(file)
    end
  end

  it "attaches its content and completes" do
    file = export(status: "processing")
    freeze_time do
      file.attach_content!(io: StringIO.new("a,b\n1,2\n"), filename: "employees.csv", content_type: "text/csv", row_count: 1)
      file.reload
      expect(file).to be_completed
      expect(file.row_count).to eq(1)
      expect(file.completed_at).to eq(Time.current)
      expect(file.file.download).to eq("a,b\n1,2\n")
      expect(file.file.filename.to_s).to eq("employees.csv")
    end
  end
end
