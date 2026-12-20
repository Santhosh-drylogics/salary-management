require "rails_helper"

RSpec.describe PayrollEntry do
  it { is_expected.to belong_to(:payroll_run) }
  it { is_expected.to belong_to(:employee) }
  it { is_expected.to have_many(:payroll_line_items).dependent(:delete_all) }

  it "accepts only ok and error statuses" do
    expect(described_class.new(status: "warning").tap(&:valid?).errors[:status]).to be_present
  end

  it "orders line items by display order and groups them by kind" do
    entry = make_payroll_entry
    pf = make_line_item(entry, code: "PF_EE", kind: "deduction", display_order: 500)
    hra = make_line_item(entry, code: "HRA", display_order: 20)
    basic = make_line_item(entry, code: "BASIC", display_order: 10)
    entry.reload
    expect(entry.payroll_line_items).to eq([ basic, hra, pf ])
    expect(entry.lines_by_kind).to eq("earning" => [ basic, hra ], "deduction" => [ pf ])
  end

  describe "#readonly?" do
    it "is editable while the run is not approved" do
      entry = make_payroll_entry
      expect(entry).not_to be_readonly
      expect(entry.update(gross: 100)).to be true
    end

    it "is not read-only before it is saved or without a run" do
      expect(described_class.new).not_to be_readonly
      entry = make_payroll_entry
      entry.payroll_run = nil
      expect(entry).not_to be_readonly
    end

    it "is read-only once the run is approved, in the model and the database" do
      entry = make_payroll_entry
      line = make_line_item(entry, code: "BASIC")
      approve!(entry.payroll_run)
      entry.reload
      expect(entry).to be_readonly
      expect { entry.update!(gross: 1) }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect_locked { described_class.where(id: entry.id).update_all(gross: 1) }
      expect_locked { line.update!(amount: 1) }
      expect_locked { make_line_item(entry, code: "HRA") }
    end

    it "still honours an explicit readonly! flag" do
      entry = make_payroll_entry
      entry.readonly!
      expect(entry).to be_readonly
    end
  end
end
