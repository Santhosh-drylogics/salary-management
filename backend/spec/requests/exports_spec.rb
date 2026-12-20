require "rails_helper"

RSpec.describe "Exports (breakdowns, register, export files)" do
  include ActiveJob::TestHelper
  include_context "org fixture"
  include_context "payroll setup"

  let(:hr_admin) { create(:user, :hr_admin) }
  let(:finance) { create(:user, :finance_manager) }
  let!(:compensation) do
    eng_in.update!(work_state: "KA", date_of_joining: Date.new(2024, 1, 1))
    create(:compensation, :approved, employee: eng_in, annual_ctc: 1_200_000)
  end

  def xlsx(body)
    file = Tempfile.new([ "x", ".xlsx" ], binmode: true)
    file.write(body)
    file.flush
    Roo::Excelx.new(file.path)
  end

  # roo doesn't read formulas that have no cached value, so read the sheet XML.
  def sheet_xml(body, index = 1)
    Zip::InputStream.open(StringIO.new(body)) do |io|
      while (entry = io.get_next_entry)
        return io.read if entry.name == "xl/worksheets/sheet#{index}.xml"
      end
    end
  end

  describe "salary breakdown" do
    it "returns JSON with components, totals and the tax working" do
      get "/api/v1/employees/#{eng_in.id}/breakdown", headers: auth_headers(finance)
      expect(response).to have_http_status(:ok)
      expect(json["rows"].map { _1["code"] }).to include("BASIC", "HRA", "SPECIAL", "PF_ER", "GRATUITY", "PF_EE", "PT")
      expect(json["totals"]["ctc"]["annual"]).to eq("1200000.0")
      expect(json["unverified"]).to be true
    end

    it "exports .xlsx with numeric cells and formula totals" do
      get "/api/v1/employees/#{eng_in.id}/breakdown.xlsx", headers: auth_headers(finance)
      expect(response.media_type).to eq(FileDownloads::XLSX)
      expect(response.headers["Content-Disposition"]).to include("salary-breakdown.xlsx")
      sheet = xlsx(response.body).sheet(0)
      rows = (1..sheet.last_row).map { sheet.row(_1) }
      basic = rows.find { _1[1] == "BASIC" }
      expect(basic[2]).to eq(40_000)
      expect(basic[3]).to eq(480_000)
      gross_row = (1..sheet.last_row).find { sheet.cell(_1, 1) == "Gross salary" }
      expect(sheet_xml(response.body)).to match(%r{<c r="D#{gross_row}"[^>]*><f>SUM\(D\d+:D\d+\)</f>})
      expect(AuditLog.where(action: "breakdown.download")).to exist
    end

    it "neutralises formula injection in names" do
      eng_in.update!(first_name: "=HYPERLINK(\"http://evil\")")
      get "/api/v1/employees/#{eng_in.id}/breakdown.xlsx", headers: auth_headers(finance)
      sheet = xlsx(response.body).sheet(0)
      expect((1..sheet.last_row).map { sheet.cell(_1, 2) }.grep(/HYPERLINK/)).to be_present # stored as text
      expect(sheet_xml(response.body)).not_to include("<f>HYPERLINK")
    end

    it "exports a .pdf containing every component and the totals" do
      get "/api/v1/employees/#{eng_in.id}/breakdown.pdf", headers: auth_headers(finance)
      expect(response.media_type).to eq("application/pdf")
      text = PDF::Reader.new(StringIO.new(response.body)).pages.map(&:text).join
      expect(text).to include("Basic", "House Rent Allowance", "Special Allowance", "Provident Fund (employer)",
                              "Gratuity", "12,00,000.00", "Net take-home")
    end

    it "previews an unsaved CTC (needs salaries.create) and hides other employees (404)" do
      get "/api/v1/employees/#{eng_in.id}/breakdown/preview", params: { annual_ctc: 600_000, salary_structure_id: structure.id },
                                                               headers: auth_headers(finance)
      expect(response).to have_http_status(:forbidden)
      manager = create(:user, :hr_manager, departments: [ eng ])
      get "/api/v1/employees/#{eng_in.id}/breakdown/preview", params: { annual_ctc: 600_000, salary_structure_id: structure.id },
                                                               headers: auth_headers(manager)
      expect(json["totals"]["ctc"]["annual"]).to eq("600000.0")
      get "/api/v1/employees/#{fin_in.id}/breakdown/preview", params: { annual_ctc: 600_000, salary_structure_id: structure.id },
                                                               headers: auth_headers(manager)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "export files" do
    it "rejects an unknown export kind with 400, not a server error" do
      post "/api/v1/exports", params: { kind: "nope" }, headers: auth_headers(hr_admin)
      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to eq("unknown export kind")
    end

    it "generates a bulk breakdown for the requester's scope only" do
      create(:compensation, :approved, employee: fin_in)
      head = create(:user, :department_head, departments: [ eng ])
      perform_enqueued_jobs do
        post "/api/v1/exports", params: { kind: "bulk_breakdown_xlsx" }, headers: auth_headers(head)
      end
      expect(response).to have_http_status(:accepted)
      export = ExportFile.last
      expect(export.reload).to be_completed
      expect(export.row_count).to eq(1)
      get "/api/v1/exports/#{export.id}/download", headers: auth_headers(head)
      book = xlsx(response.body)
      expect(book.sheets).to include("Index", eng_in.employee_code)
      expect(book.sheets).not_to include(fin_in.employee_code)
    end

    it "bundles PDFs in a zip" do
      perform_enqueued_jobs { post "/api/v1/exports", params: { kind: "bulk_breakdown_pdf" }, headers: auth_headers(finance) }
      get "/api/v1/exports/#{ExportFile.last.id}/download", headers: auth_headers(finance)
      expect(response.media_type).to eq("application/zip")
      names = []
      Zip::InputStream.open(StringIO.new(response.body)) { |io| while (entry = io.get_next_entry) do names << entry.name end }
      expect(names).to include("#{eng_in.employee_code}-salary-breakdown.pdf")
    end

    it "hides another user's file (404) and reports expired files (410)" do
      perform_enqueued_jobs { post "/api/v1/exports", params: { kind: "bulk_breakdown_xlsx" }, headers: auth_headers(finance) }
      export = ExportFile.last
      get "/api/v1/exports/#{export.id}/download", headers: auth_headers(hr_admin)
      expect(response).to have_http_status(:not_found)
      travel(ExportFile::RETENTION + 1.day) do
        get "/api/v1/exports/#{export.id}/download", headers: auth_headers(finance)
        expect(response).to have_http_status(:gone)
      end
    end

    it "purges expired files" do
      perform_enqueued_jobs { post "/api/v1/exports", params: { kind: "bulk_breakdown_xlsx" }, headers: auth_headers(finance) }
      travel(ExportFile::RETENTION + 1.day) { PurgeExpiredExportsJob.perform_now }
      expect(ExportFile.count).to eq(0)
    end

    it "builds a payroll register with subtotals, a grand total and statutory sheet" do
      perform_enqueued_jobs do
        post "/api/v1/payroll_runs", params: { period: "2026-04" }, headers: auth_headers(hr_admin)
        post "/api/v1/payroll_runs/#{PayrollRun.last.id}/compute", headers: auth_headers(hr_admin)
        post "/api/v1/exports", params: { kind: "payroll_register_xlsx", params: { payroll_run_id: PayrollRun.last.id } },
                                headers: auth_headers(finance)
      end
      export = ExportFile.last
      expect(export).to be_completed
      get "/api/v1/exports/#{export.id}/download", headers: auth_headers(finance)
      book = xlsx(response.body)
      expect(book.sheets).to eq(%w[Register Summary Statutory])
      sheet = book.sheet("Register")
      header = sheet.row(3)
      net_col = header.index("Net pay") + 1
      row = (4..sheet.last_row).find { sheet.cell(_1, 1) == eng_in.employee_code }
      expect(sheet.cell(row, net_col)).to eq(PayrollEntry.find_by(employee: eng_in).net_pay.to_f)
      total_row = (1..sheet.last_row).find { sheet.cell(_1, 1) == "Grand total" }
      expect(sheet_xml(response.body).scan(%r{<c r="[A-Z]+#{total_row}"[^>]*><f>(SUBTOTAL\(9,[^<]+)</f>}).size).to be >= 5
    end
  end
end
