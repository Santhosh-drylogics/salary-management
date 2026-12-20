require "rails_helper"

RSpec.describe Exports::Formats do
  describe ".inr" do
    {
      0 => "0.00", 7 => "7.00", 999.999 => "1,000.00", "1234.5" => "1,234.50", 100_000 => "1,00,000.00",
      1_234_567.891 => "12,34,567.89", BigDecimal("-98765432.1") => "-9,87,65,432.10", -12 => "-12.00"
    }.each do |value, text|
      it "formats #{value.inspect} as #{text}" do
        expect(described_class.inr(value)).to eq(text)
      end
    end
  end

  it "builds the shared workbook styles" do
    workbook = Axlsx::Package.new.workbook
    styles = described_class.styles(workbook)
    expect(styles.keys).to contain_exactly(:title, :label, :head, :money, :money_bold, :total, :bold, :section, :warn, :diff, :text)
    expect(styles.values).to all(be_an(Integer))
    money = workbook.styles.cellXfs[styles[:money]]
    expect(workbook.styles.numFmts.find { |f| f.numFmtId == money.numFmtId }.formatCode).to eq(described_class::INR)
  end

  it "makes Excel-safe sheet names of at most 31 characters" do
    expect(described_class.sheet_name("a/b\\c[d]e*f?g:h")).to eq("a-b-c-d-e-f-g-h")
    expect(described_class.sheet_name("x" * 40).length).to eq(31)
    expect(described_class.sheet_name(:E001)).to eq("E001")
  end

  it "makes safe file names" do
    expect(described_class.filename("E 001/../é.pdf")).to eq("E-001-..-.pdf")
  end
end
