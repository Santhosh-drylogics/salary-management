# frozen_string_literal: true

module Api
  module V1
    # Renders a salary breakdown in the requested format (shared by the
    # compensation and employee endpoints).
    class BreakdownResponder
      def initialize(controller, employee, compensation, statement = nil)
        @c = controller
        @employee = employee
        @compensation = compensation
        @statement = statement || Breakdowns::Statement.for_compensation(compensation)
      end

      def respond(format)
        base = "#{Exports::Formats.filename(@employee.employee_code)}-salary-breakdown"
        meta = { employee_id: @employee.id, compensation_id: @compensation&.id }
        case format
        when "xlsx"
          @c.send(:send_generated, Exports::BreakdownWorkbook.xlsx(employee: @employee, compensation: @compensation, statement: @statement),
                  filename: "#{base}.xlsx", type: FileDownloads::XLSX, audit_action: "breakdown.download", resource: @employee, metadata: meta)
        when "pdf"
          @c.send(:send_generated, Exports::BreakdownPdf.render(employee: @employee, compensation: @compensation, statement: @statement),
                  filename: "#{base}.pdf", type: "application/pdf", audit_action: "breakdown.download", resource: @employee, metadata: meta)
        else
          @c.render json: StatementSerializer.new(@statement).as_json.merge(
            compensation: @compensation && CompensationSerializer.new(@compensation).as_json
          )
        end
      end
    end
  end
end
