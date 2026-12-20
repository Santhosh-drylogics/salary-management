require "rails_helper"

RSpec.describe India do
  describe ".financial_year" do
    it "runs April to March" do
      expect(described_class.financial_year(Date.new(2026, 4, 1))).to eq("2026-27")
      expect(described_class.financial_year(Date.new(2027, 3, 31))).to eq("2026-27")
      expect(described_class.financial_year(Date.new(2099, 12, 1))).to eq("2099-00")
    end
  end

  it "gives the first and last day of a financial year" do
    expect(described_class.fy_start("2026-27")).to eq(Date.new(2026, 4, 1))
    expect(described_class.fy_end("2026-27")).to eq(Date.new(2027, 3, 31))
  end

  describe ".mask" do
    it "shows the first five and last character of a PAN" do
      expect(described_class.mask("ABCDE1234F")).to eq("ABCDE****F")
    end

    it "honours custom visible lengths" do
      expect(described_class.mask("123456789012", visible_start: 0, visible_end: 4)).to eq("********9012")
    end

    it "masks short values entirely and returns nil for blanks" do
      expect(described_class.mask("ABC123")).to eq("******")
      expect(described_class.mask("")).to be_nil
      expect(described_class.mask(nil)).to be_nil
    end
  end

  it "validates identifiers with its formats" do
    expect("ABCDE1234F").to match(described_class::PAN_FORMAT)
    expect("HDFC0001234").to match(described_class::IFSC_FORMAT)
    expect("HDFC1001234").not_to match(described_class::IFSC_FORMAT)
    expect(described_class::STATES).to include("KA" => "Karnataka", "TN" => "Tamil Nadu")
  end
end
