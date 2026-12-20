require "rails_helper"

RSpec.describe TaxDeclaration do
  let(:employee) { create(:employee) }

  subject { described_class.new(employee:, financial_year: "2026-27") }

  it { is_expected.to belong_to(:employee) }
  it { is_expected.to belong_to(:entered_by).class_name("User").optional }
  it { is_expected.to validate_presence_of(:financial_year) }

  it "has one declaration per employee per financial year" do
    described_class.create!(employee:, financial_year: "2026-27")
    expect(described_class.new(employee:, financial_year: "2026-27")).not_to be_valid
    expect(described_class.new(employee:, financial_year: "2027-28")).to be_valid
    expect(described_class.new(employee: create(:employee), financial_year: "2026-27")).to be_valid
  end
  it { is_expected.to validate_numericality_of(:monthly_rent).is_greater_than_or_equal_to(0) }

  it "requires a YYYY-YY financial year" do
    expect(described_class.new(employee:, financial_year: "2026")).not_to be_valid
  end

  it "accepts only the new and old regimes" do
    expect(described_class.new(employee:, financial_year: "2026-27", regime: "flat")).not_to be_valid
  end

  it "requires every declared item to be a non-negative amount" do
    d = described_class.new(employee:, financial_year: "2026-27", items: { "80C" => "150000.50", "80D" => "-5", "80E" => "abc" })
    expect(d).not_to be_valid
    expect(d.errors[:items]).to contain_exactly("80D must be a non-negative amount", "80E must be a non-negative amount")
  end

  it "converts items to BigDecimal amounts for the engine" do
    d = described_class.new(employee:, financial_year: "2026-27", regime: "old", items: { "80C" => 150_000, "80D" => "25000.5" },
                            monthly_rent: 20_000, metro_city: true)
    expect(d.item_amounts).to eq("80C" => BigDecimal("150000"), "80D" => BigDecimal("25000.5"))
    expect(d.as_engine_data).to eq(regime: "old", items: d.item_amounts, monthly_rent: BigDecimal("20000"), metro_city: true)
  end
end
