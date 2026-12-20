require "rails_helper"

RSpec.describe Employee do
  subject(:employee) { build(:employee) }

  describe "associations" do
    it { is_expected.to belong_to(:department) }
    it { is_expected.to belong_to(:designation) }
    it { is_expected.to belong_to(:user).optional }
    it { is_expected.to have_many(:compensations).dependent(:destroy) }
    it { is_expected.to have_many(:tax_declarations).dependent(:destroy) }
    it { is_expected.to have_many(:payroll_entries).dependent(:restrict_with_error) }
    it { is_expected.to have_many(:payroll_inputs).dependent(:destroy) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:employee_code) }
    it { is_expected.to validate_uniqueness_of(:employee_code) }
    it { is_expected.to validate_presence_of(:first_name) }
    it { is_expected.to validate_presence_of(:last_name) }
    it { is_expected.to validate_presence_of(:email) }

    it "normalizes email and country code" do
      e = build(:employee, email: "  Asha@Example.COM ", country_code: " in ")
      expect([ e.email, e.country_code ]).to eq([ "asha@example.com", "IN" ])
    end

    it "keeps email unique and well-formed" do
      create(:employee, email: "dup@example.com")
      expect(build(:employee, email: "DUP@example.com")).not_to be_valid
      expect(build(:employee, email: "not-an-email")).not_to be_valid
    end

    it "requires a two-letter country code" do
      expect(build(:employee, country_code: "IND")).not_to be_valid
    end

    it "rejects an unknown tax regime" do
      expect(build(:employee, tax_regime: "flat")).not_to be_valid
      expect(build(:employee, tax_regime: "old")).to be_regime_old
    end

    {
      pan: [ " abcde1234f ", "ABCDE1234F", "ABCD1234F", "must look like ABCDE1234F" ],
      ifsc: [ "hdfc0001234", "HDFC0001234", "HDFC1001234", "must look like HDFC0001234" ],
      uan: [ "1001 2345 6789", "100123456789", "12345", "must be 12 digits" ],
      esi_number: [ "12345 67890", "1234567890", "123456789012", "must be 10 or 17 digits" ],
      bank_account_number: [ "1234 5678 9012", "123456789012", "12345", "must be 6–18 digits" ],
      work_state: [ "ka", "KA", "ZZ", "is not an Indian state code" ]
    }.each do |attr, (raw, normalized, bad, message)|
      it "normalizes and validates #{attr}" do
        good = build(:employee, attr => raw)
        expect(good.public_send(attr)).to eq(normalized)
        expect(good).to be_valid
        wrong = build(:employee, attr => bad)
        expect(wrong).not_to be_valid
        expect(wrong.errors[attr]).to include(message)
      end
    end

    it "treats blank Indian identifiers as absent" do
      e = build(:employee, pan: "  ", uan: " ", ifsc: "", work_state: "", esi_number: "", bank_account_number: " ")
      expect([ e.pan, e.uan, e.ifsc, e.work_state, e.esi_number, e.bank_account_number ]).to all(be_nil)
      expect(e).to be_valid
    end

    it "accepts a 17-digit ESI number" do
      expect(build(:employee, esi_number: "12345678901234567")).to be_valid
    end

    it "keeps PAN unique" do
      create(:employee, pan: "ABCDE1234F")
      dup = build(:employee, pan: "abcde1234f")
      expect(dup).not_to be_valid
      expect(dup.errors[:pan]).to include("has already been taken")
    end

    it "requires the designation to belong to the employee's department" do
      other = create(:designation)
      e = build(:employee, designation: other)
      expect(e).not_to be_valid
      expect(e.errors[:designation]).to include("must belong to the employee's department")
    end

    it "skips the designation check when designation or department is missing" do
      e = build(:employee, designation: nil)
      expect(e).not_to be_valid
      expect(e.errors[:designation]).to eq([ "must exist" ])
      e = build(:employee, department: nil, designation: create(:designation))
      e.valid?
      expect(e.errors[:designation]).to be_empty
    end

    it "requires the leaving date on or after the joining date" do
      e = build(:employee, date_of_joining: Date.new(2026, 4, 10), date_of_leaving: Date.new(2026, 4, 9))
      expect(e).not_to be_valid
      expect(e.errors[:date_of_leaving]).to include("must be on or after the date of joining")
      e.date_of_leaving = Date.new(2026, 4, 10)
      expect(e).to be_valid
      expect(build(:employee, date_of_joining: nil, date_of_leaving: Date.new(2020, 1, 1))).to be_valid
    end

    it "is backed by a database check on the leaving date" do
      e = build(:employee, date_of_joining: Date.new(2026, 4, 10), date_of_leaving: Date.new(2026, 4, 9))
      expect { e.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /employees_leaving_after_joining/)
    end
  end

  describe "PII encryption" do
    it "stores PAN and bank account encrypted but still finds by PAN" do
      e = create(:employee, pan: "ABCDE1234F", bank_account_number: "123456789012")
      raw = described_class.connection.select_one("SELECT pan, bank_account_number FROM employees WHERE id = #{e.id}")
      expect(raw.values).to all(be_present)
      expect(raw["pan"]).not_to include("ABCDE1234F")
      expect(raw["bank_account_number"]).not_to include("123456789012")
      expect(described_class.find_by(pan: "ABCDE1234F")).to eq(e)
      expect(e.reload.bank_account_number).to eq("123456789012")
    end
  end

  describe "scopes" do
    let!(:asha) { create(:employee, first_name: "Asha", last_name: "Rao", email: "asha@example.com", employee_code: "E90001") }
    let!(:bob) { create(:employee, first_name: "Bob", last_name: "Smith", email: "bob@corp.test", country_code: "US") }

    it "searches name, email and code case-insensitively" do
      expect(described_class.search("asha")).to contain_exactly(asha)
      expect(described_class.search(" SMITH ")).to contain_exactly(bob)
      expect(described_class.search("corp.test")).to contain_exactly(bob)
      expect(described_class.search("e90001")).to contain_exactly(asha)
    end

    it "treats LIKE wildcards in the term literally" do
      expect(described_class.search("%")).to be_empty
    end

    it "returns everyone for a blank term" do
      expect(described_class.search(" ")).to contain_exactly(asha, bob)
      expect(described_class.search(nil)).to contain_exactly(asha, bob)
    end

    it "lists India employees" do
      expect(described_class.india).to contain_exactly(asha)
    end
  end

  it "has a full name" do
    expect(build(:employee, first_name: "Asha", last_name: "Rao").full_name).to eq("Asha Rao")
  end

  describe "#current_compensation" do
    let(:employee) { create(:employee) }

    it "is the latest approved compensation in force on the date" do
      old = create(:compensation, :approved, employee:, effective_from: Date.new(2025, 4, 1))
      current = create(:compensation, :approved, employee:, effective_from: Date.new(2026, 4, 1))
      create(:compensation, :approved, employee:, effective_from: Date.new(2027, 4, 1))
      create(:compensation, employee:, effective_from: Date.new(2026, 5, 1)) # pending
      employee.reload
      expect(employee.current_compensation(Date.new(2026, 6, 1))).to eq(current)
      expect(employee.current_compensation(Date.new(2025, 6, 1))).to eq(old)
      expect(employee.current_compensation(Date.new(2025, 1, 1))).to be_nil
    end

    it "defaults to today" do
      comp = create(:compensation, :approved, employee:, effective_from: Date.new(2026, 4, 1))
      travel_to(Date.new(2026, 4, 2)) { expect(employee.reload.current_compensation).to eq(comp) }
      travel_to(Date.new(2026, 3, 31)) { expect(employee.reload.current_compensation).to be_nil }
    end
  end

  describe "#employed_during?" do
    let(:from) { Date.new(2026, 4, 1) }
    let(:to) { Date.new(2026, 4, 30) }

    it "is true with no joining or leaving date" do
      expect(build(:employee).employed_during?(from, to)).to be true
    end

    it "checks joining and leaving dates against the window" do
      expect(build(:employee, date_of_joining: Date.new(2026, 4, 30)).employed_during?(from, to)).to be true
      expect(build(:employee, date_of_joining: Date.new(2026, 5, 1)).employed_during?(from, to)).to be false
      expect(build(:employee, date_of_leaving: Date.new(2026, 4, 1)).employed_during?(from, to)).to be true
      expect(build(:employee, date_of_leaving: Date.new(2026, 3, 31)).employed_during?(from, to)).to be false
    end
  end
end
