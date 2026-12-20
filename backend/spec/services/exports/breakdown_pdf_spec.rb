require "rails_helper"

RSpec.describe Exports::BreakdownPdf do
  include_context "payroll setup"

  let(:department) { create(:department, name: "Engineering") }
  let(:employee) do
    create(:employee, department:, designation: create(:designation, department:, name: "Engineer"), first_name: "Asha",
                      last_name: "Rao", employee_code: "E00042", work_state: "KA")
  end

  around { |example| travel_to(Time.zone.local(2026, 6, 15, 10, 30)) { example.run } }

  def reader(data) = PDF::Reader.new(StringIO.new(data))

  describe ".render (salary breakdown)" do
    let(:compensation) { create(:compensation, :approved, employee:, annual_ctc: 1_200_000) }
    let(:statement) { Breakdowns::Statement.for_compensation(compensation) }

    it "renders a titled A4 PDF with facts, sections, totals and the tax working" do
      data = described_class.render(employee:, compensation:, statement:)
      pdf = reader(data)
      text = pdf_text(data)

      expect(pdf.info[:Title]).to eq("Salary breakdown – E00042")
      expect(pdf.info[:Creator]).to eq("Salary Assessment")
      expect(pdf.pages.first.attributes[:MediaBox].map(&:round)).to eq([ 0, 0, 595, 842 ])
      expect(text).to include("Salary Assessment", "Salary breakdown", "Asha Rao · E00042", "Engineering · Engineer")
      expect(text).to include("Statutory values not yet verified by Finance – for review only.")
      expect(text).to match(/Annual CTC \(INR\)\s+Effective from\s+Structure\s+Tax regime/)
      expect(text).to match(/12,00,000\.00\s+01 Apr 2026\s+Standard India v1\s+New/)
      expect(text).to match(/Earnings.*Basic\s+40,000\.00\s+4,80,000\.00/m)
      expect(text).to include("Employer contributions", "Deductions")
      expect(text).to match(/Cost to company \(CTC\)\s+1,00,000\.00\s+12,00,000\.00/)
      expect(text).to include("Gross salary", "Total deductions (estimated)", "Net take-home (estimated)")
      expect(text).to include("Income tax working (new regime, estimated)", "Projected taxable salary", "Taxable income",
                              "Annual tax incl. cess")
      expect(text).to include("Generated 15 Jun 2026 10:30 by Salary Assessment · page 1 of 1")
    end

    it "renders a preview without compensation, skipping empty sections and the unverified warning" do
      money = ->(annual) { { monthly: BigDecimal(annual) / 12, annual: BigDecimal(annual) } }
      statement = Payroll::AnnualStatement::Result.new(
        annual_ctc: BigDecimal("120000"), trace: [], unverified: false,
        rows: [ Payroll::AnnualStatement::Row.new(code: "BASIC", name: "Basic", kind: "earning", monthly: BigDecimal("10000"),
                                                  annual: BigDecimal("120000")) ],
        totals: { gross: money.("120000"), ctc: money.("120000"), deductions: money.("0"), net_pay: money.("120000") },
        tax: { regime: "old", projected: { taxable: "120000" }, deductions: [ { label: "Section 80C", amount: "1500" } ],
               taxable_income: "118500", annual_tax: "0" }
      )
      text = pdf_text(described_class.render(employee:, compensation: nil, statement:))

      expect(text).to match(/1,20,000\.00\s+Preview\s+-\s+Old/)
      expect(text).not_to include("not yet verified", "Employer contributions", "Deductions\n")
      expect(text).to match(/less Section 80C\s+1,500\.00/)
      expect(text).to match(/Taxable income\s+1,18,500\.00/)
    end
  end

  describe ".payslip" do
    let(:run) { payroll_run!(period: Date.new(2026, 5, 1), status: "computed") }
    let(:entry) do
      payroll_entry!(run, employee, gross: 96_276, deductions: 2_000, net: 94_276, paid_days: 30, lop_days: 1,
                                    snapshot: { "rules_unverified" => true, "tax" => { "regime" => "old" } },
                                    lines: [ line_item("PF_EE", "Provident Fund (employee)", "deduction", 1_800, 500),
                                             line_item("BASIC", "Basic", "earning", 40_000, 10),
                                             line_item("PT", "Professional Tax", "deduction", 200, 520) ])
    end

    it "renders earnings then deductions, totals and draft status" do
      data = described_class.payslip(entry)
      text = pdf_text(data)

      expect(reader(data).info[:Title]).to eq("Payslip – E00042")
      expect(text).to include("Payslip – May 2026", "Asha Rao · E00042", "not yet verified by Finance")
      expect(text).to match(/Paid days\s+LOP days\s+Tax regime\s+Status/)
      expect(text).to match(/30\.0\s+1\.0\s+Old\s+Draft/)
      expect(text).to match(/Earnings\s+Basic\s+40,000\.00\s+Deductions\s+Provident Fund \(employee\)\s+1,800\.00\s+Professional Tax\s+200\.00/m)
      expect(text).not_to include("Employer contributions")
      expect(text).to match(/Gross pay\s+96,276\.00\s+Total deductions\s+2,000\.00\s+Net pay\s+94,276\.00/m)
    end

    it "is final once the run is approved, lists employer contributions, and has no warning for verified rules" do
      entry.update!(snapshot: { "tax" => { "regime" => "new" } })
      entry.payroll_line_items.create!(line_item("PF_ER", "PF (employer)", "employer_contribution", 1_800, 600))
      approve_run!(run)

      text = pdf_text(described_class.payslip(entry.reload))
      expect(text).to match(/New\s+Final/)
      expect(text).to match(/Employer contributions\s+PF \(employer\)\s+1,800\.00\s+Gross pay/m)
      expect(text).not_to include("not yet verified")
    end
  end
end
