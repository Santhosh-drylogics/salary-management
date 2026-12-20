require "rails_helper"

RSpec.describe PayrollRun do
  subject { make_payroll_run }

  it { is_expected.to belong_to(:statutory_rule_set) }
  it { is_expected.to belong_to(:prepared_by).class_name("User") }
  it { is_expected.to belong_to(:approved_by).class_name("User").optional }
  it { is_expected.to have_many(:payroll_inputs).dependent(:destroy) }
  it { is_expected.to have_many(:payroll_entries).dependent(:destroy) }
  it { is_expected.to validate_presence_of(:period) }
  it { is_expected.to validate_uniqueness_of(:period) }

  it "starts as a draft and rejects unknown statuses" do
    run = make_payroll_run
    expect(run).to be_draft
    run.status = "paid"
    expect(run).not_to be_valid
  end

  it "requires the period to be the first of a month" do
    run = described_class.new(period: Date.new(2026, 4, 2))
    run.valid?
    expect(run.errors[:period]).to include("must be the first day of a month")
    run.period = nil
    run.valid?
    expect(run.errors[:period]).to eq([ "can't be blank" ])
  end

  it "is backed by a database check on the period" do
    run = described_class.new(period: Date.new(2026, 4, 2), statutory_rule_set: create(:statutory_rule_set), prepared_by: create(:user))
    expect { run.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /payroll_runs_period_first_of_month/)
  end

  it "describes its period" do
    run = described_class.new(period: Date.new(2027, 2, 1))
    expect(run.label).to eq("February 2027")
    expect(run.period_end).to eq(Date.new(2027, 2, 28))
    expect(run.financial_year).to eq("2026-27")
  end

  it "reports progress" do
    run = described_class.new(total_employees: 10, computed_count: 7, error_count: 1)
    expect(run.progress).to eq(total: 10, computed: 7, errors: 1)
  end

  describe "locking" do
    it "is locked once approved" do
      run = make_payroll_run
      expect(run).not_to be_locked
      approve!(run)
      expect(run).to be_locked
      expect(described_class.locked).to contain_exactly(run)
    end

    it "moves through the computing states before approval" do
      run = make_payroll_run
      %w[computing computed failed computing computed].each { |s| run.update!(status: s) }
      expect(run.reload).to be_computed
    end

    it "can't be changed or deleted after approval (database trigger)" do
      run = approve!(make_payroll_run)
      expect_locked { run.update_column(:needs_recompute, true) }
      expect_locked { described_class.where(id: run.id).delete_all }
      expect(run.reload).to be_approved
    end

    it "rejects new inputs and entries for an approved run (database trigger)" do
      run = approve!(make_payroll_run)
      employee = create(:employee)
      expect_locked { PayrollInput.create!(payroll_run: run, employee:) }
      expect_locked { PayrollEntry.create!(payroll_run: run, employee:) }
    end
  end
end
