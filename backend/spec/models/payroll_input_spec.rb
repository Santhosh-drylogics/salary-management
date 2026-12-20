require "rails_helper"

RSpec.describe PayrollInput do
  let(:run) { make_payroll_run }
  let(:employee) { create(:employee) }

  def input(**attrs) = described_class.new(payroll_run: run, employee:, **attrs)

  it { is_expected.to belong_to(:payroll_run) }
  it { is_expected.to belong_to(:employee) }
  it { is_expected.to belong_to(:updated_by).class_name("User").optional }

  it "keeps LOP days between 0 and 31" do
    expect(input(lop_days: -1)).not_to be_valid
    expect(input(lop_days: 31.5)).not_to be_valid
    expect(input(lop_days: 2.5)).to be_valid
  end

  it "has one input per employee per run" do
    input.save!
    dup = input
    expect(dup).not_to be_valid
    expect(dup.errors[:employee_id]).to include("has already been taken")
  end

  describe "items" do
    it "accepts well-formed earnings and deductions" do
      expect(input(items: [ { "label" => "Bonus", "kind" => "earning", "amount" => "5000.50" },
                            { "label" => "Advance", "kind" => "deduction", "amount" => 100 } ])).to be_valid
    end

    it "must be a list" do
      i = input(items: { "label" => "Bonus" })
      expect(i).not_to be_valid
      expect(i.errors[:items]).to include("must be a list")
    end

    it "reports each bad row by number" do
      i = input(items: [
        { "label" => "Ok", "kind" => "earning", "amount" => "1" },
        { "label" => "", "kind" => "earning", "amount" => "1" },
        { "label" => "X", "kind" => "perk", "amount" => "1" },
        { "label" => "X", "kind" => "deduction", "amount" => "-1" },
        { "label" => "X", "kind" => "earning", "amount" => "1.234" },
        "not a hash"
      ])
      expect(i).not_to be_valid
      expect(i.errors[:items].map { |m| m[/row \d+/] }).to eq([ "row 2", "row 3", "row 4", "row 5", "row 6" ])
    end
  end

  it "converts items for the engine, taxable unless stated" do
    i = input(items: [ { "label" => "Bonus", "kind" => "earning", "amount" => "5000.50" },
                       { "label" => "Reimb", "kind" => "earning", "amount" => 300, "taxable" => false } ])
    expect(i.engine_items).to eq([
      { label: "Bonus", kind: "earning", amount: BigDecimal("5000.50"), taxable: true },
      { label: "Reimb", kind: "earning", amount: BigDecimal("300"), taxable: false }
    ])
  end

  it "is backed by a database check on LOP days" do
    expect { input(lop_days: 40).save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /payroll_inputs_lop_range/)
  end
end
