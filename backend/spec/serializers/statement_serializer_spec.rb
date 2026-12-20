require "rails_helper"

RSpec.describe StatementSerializer do
  def row(**attrs) = Payroll::AnnualStatement::Row.new(**attrs)

  let(:statement) do
    Payroll::AnnualStatement::Result.new(
      annual_ctc: BigDecimal("1200000"),
      rows: [ row(code: "BASIC", name: "Basic", kind: "earning", monthly: BigDecimal("40000"), annual: BigDecimal("480000")),
              row(code: "PF_EE", name: "PF", kind: "deduction", monthly: 1800, annual: BigDecimal("21600.50")) ],
      totals: { gross: { monthly: BigDecimal("100000"), annual: BigDecimal("1200000") } },
      tax: { regime: "new", annual: "0" }, trace: [ "step" ], unverified: true
    )
  end

  it "formats every amount as a plain decimal string and passes tax and trace through" do
    expect(described_class.new(statement).as_json).to eq(
      annual_ctc: "1200000.0",
      rows: [ { code: "BASIC", name: "Basic", kind: "earning", monthly: "40000.0", annual: "480000.0" },
              { code: "PF_EE", name: "PF", kind: "deduction", monthly: "1800.0", annual: "21600.5" } ],
      totals: { gross: { monthly: "100000.0", annual: "1200000.0" } },
      tax: { regime: "new", annual: "0" }, trace: [ "step" ], unverified: true
    )
  end

  it "never uses scientific notation" do
    big = Payroll::AnnualStatement::Result.new(annual_ctc: BigDecimal("12345678901.25"), rows: [], totals: {}, tax: nil,
                                               trace: [], unverified: false)
    expect(described_class.new(big).as_json[:annual_ctc]).to eq("12345678901.25")
  end
end
