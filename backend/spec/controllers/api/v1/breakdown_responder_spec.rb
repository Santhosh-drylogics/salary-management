require "rails_helper"

# A plain object, not a controller: it renders through the controller it is given.
RSpec.describe Api::V1::BreakdownResponder, type: :responder do
  subject(:responder) { described_class.new(controller, employee, compensation, statement) }

  let(:controller) { spy("controller") }
  let(:employee) { build_stubbed(:employee, employee_code: "E 001/x") }
  let(:compensation) { instance_double(Compensation, id: 42) }
  let(:statement) { instance_double(Breakdowns::Statement) }
  let(:meta) { { employee_id: employee.id, compensation_id: 42 } }

  describe "#initialize" do
    it "builds the statement from the compensation when none is given" do
      allow(Breakdowns::Statement).to receive(:for_compensation).with(compensation).and_return(statement)
      allow(Exports::BreakdownPdf).to receive(:render).and_return("pdf")

      described_class.new(controller, employee, compensation).respond("pdf")

      expect(Exports::BreakdownPdf).to have_received(:render).with(employee:, compensation:, statement:)
    end

    it "uses the given statement as is" do
      allow(Breakdowns::Statement).to receive(:for_compensation)

      responder

      expect(Breakdowns::Statement).not_to have_received(:for_compensation)
    end
  end

  describe "#respond" do
    it "sends an xlsx workbook with a sanitized filename and audits it" do
      allow(Exports::BreakdownWorkbook).to receive(:xlsx).with(employee:, compensation:, statement:).and_return("xlsx-bytes")

      responder.respond("xlsx")

      expect(controller).to have_received(:send_generated).with(
        "xlsx-bytes", filename: "E-001-x-salary-breakdown.xlsx", type: FileDownloads::XLSX,
                      audit_action: "breakdown.download", resource: employee, metadata: meta
      )
    end

    it "sends a pdf" do
      allow(Exports::BreakdownPdf).to receive(:render).with(employee:, compensation:, statement:).and_return("pdf-bytes")

      responder.respond("pdf")

      expect(controller).to have_received(:send_generated).with(
        "pdf-bytes", filename: "E-001-x-salary-breakdown.pdf", type: "application/pdf",
                     audit_action: "breakdown.download", resource: employee, metadata: meta
      )
    end

    it "renders the statement and compensation as JSON by default" do
      allow(StatementSerializer).to receive(:new).with(statement)
        .and_return(instance_double(StatementSerializer, as_json: { lines: [] }))
      allow(CompensationSerializer).to receive(:new).with(compensation)
        .and_return(instance_double(CompensationSerializer, as_json: { id: 42 }))

      responder.respond("json")

      expect(controller).to have_received(:render).with(json: { lines: [], compensation: { id: 42 } })
    end

    context "without a compensation (preview)" do
      let(:compensation) { nil }

      before do
        allow(StatementSerializer).to receive(:new).and_return(instance_double(StatementSerializer, as_json: { lines: [] }))
        allow(CompensationSerializer).to receive(:new)
      end

      it "renders a null compensation" do
        responder.respond("json")

        expect(controller).to have_received(:render).with(json: { lines: [], compensation: nil })
        expect(CompensationSerializer).not_to have_received(:new)
      end

      it "audits a download with a null compensation id" do
        allow(Exports::BreakdownPdf).to receive(:render).and_return("pdf")

        responder.respond("pdf")

        expect(controller).to have_received(:send_generated)
          .with("pdf", hash_including(metadata: { employee_id: employee.id, compensation_id: nil }))
      end
    end
  end
end
