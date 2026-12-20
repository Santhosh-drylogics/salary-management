require "rails_helper"

RSpec.describe Compensations do
  describe ".check_structure_fits!" do
    let(:employee) { create(:employee, pf_opted_out: true) }
    let(:structure) { PayrollFixtures.standard_structure! }
    let(:rules) { instance_double(Payroll::Rules) }
    let(:compensation) do
      Compensation.new(employee:, salary_structure: structure, annual_ctc: 900_000, effective_from: Date.new(2026, 5, 1))
    end

    before do
      allow(PayrollSettings).to receive(:rules_for).and_return(rules)
      allow(PayrollSettings).to receive(:breakdown).and_return(:breakdown)
    end

    it "builds a breakdown with the rules in force on the effective date" do
      described_class.check_structure_fits!(compensation)
      expect(PayrollSettings).to have_received(:rules_for).with(Date.new(2026, 5, 1))
      expect(PayrollSettings).to have_received(:breakdown).with(structure:, annual_ctc: 900_000, employee:, rules:)
      expect(compensation.errors).to be_empty
    end

    it "uses today's rules when no effective date is set" do
      compensation.effective_from = nil
      travel_to(Date.new(2026, 8, 3)) { described_class.check_structure_fits!(compensation) }
      expect(PayrollSettings).to have_received(:rules_for).with(Date.new(2026, 8, 3))
    end

    it "skips the check without a structure" do
      compensation.salary_structure = nil
      expect(described_class.check_structure_fits!(compensation)).to be_nil
      expect(PayrollSettings).not_to have_received(:breakdown)
    end

    it "skips the check for a missing or non-positive CTC" do
      [ nil, 0, -1 ].each do |ctc|
        compensation.annual_ctc = ctc
        expect(described_class.check_structure_fits!(compensation)).to be_nil
      end
      expect(PayrollSettings).not_to have_received(:breakdown)
    end

    it "turns an engine error into a validation error on annual_ctc" do
      allow(PayrollSettings).to receive(:breakdown).and_raise(Payroll::Error, "fixed components exceed it")
      expect { described_class.check_structure_fits!(compensation) }.to raise_error(ActiveRecord::RecordInvalid) { |e|
        expect(e.record).to eq(compensation)
      }
      expect(compensation.errors[:annual_ctc]).to eq([ "fixed components exceed it" ])
    end

    it "fails for real when the fixed components exceed the CTC" do
      allow(PayrollSettings).to receive(:rules_for).and_call_original
      allow(PayrollSettings).to receive(:breakdown).and_call_original
      PayrollFixtures.rule_set!
      compensation.annual_ctc = 10_000
      expect { described_class.check_structure_fits!(compensation) }.to raise_error(ActiveRecord::RecordInvalid, /exceed/)
    end
  end
end
