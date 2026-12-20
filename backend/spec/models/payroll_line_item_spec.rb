require "rails_helper"

RSpec.describe PayrollLineItem do
  it { is_expected.to belong_to(:payroll_entry) }
  it { is_expected.to validate_presence_of(:component_code) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_presence_of(:kind) }

  it "is unique per entry and component (database index)" do
    entry = make_payroll_entry
    make_line_item(entry, code: "BASIC")
    expect { make_line_item(entry, code: "BASIC") }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
