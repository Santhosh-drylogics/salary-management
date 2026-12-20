# frozen_string_literal: true

module Api
  module V1
    class CompensationsController < BaseController
      include FileDownloads

      def index
        employee = policy_scope(Employee).find(params[:employee_id])
        records = policy_scope(Compensation).where(employee:).includes(:created_by, :approved_by, :salary_structure)
                                            .order(effective_from: :desc, id: :desc)
        authorize Compensation
        render json: { data: records.map { |c| CompensationSerializer.new(c).as_json } }
      end

      def show
        compensation = find_compensation
        authorize compensation
        render json: CompensationSerializer.new(compensation).as_json
      end

      def create
        employee = policy_scope(Employee).find(params[:employee_id])
        authorize Compensation, :new?
        compensation = Compensations::Create.call(actor: current_user, employee:, attributes: create_params)
        render json: CompensationSerializer.new(compensation).as_json, status: :created
      end

      def update
        compensation = find_compensation
        authorize compensation
        # Raw requested keys are passed so the service can reject attempts to
        # change status/approver; only whitelisted keys are ever written.
        Compensations::Update.call(actor: current_user, compensation:, attributes: update_params)
        render json: CompensationSerializer.new(compensation).as_json
      end

      def destroy
        compensation = find_compensation
        authorize compensation
        Compensations::Destroy.call(actor: current_user, compensation:)
        head :no_content
      end

      def approve
        compensation = find_compensation
        authorize compensation
        Compensations::Approve.call(actor: current_user, compensation:)
        render json: CompensationSerializer.new(compensation).as_json
      end

      # Breakdown of this compensation as JSON, .xlsx or .pdf.
      def breakdown
        compensation = find_compensation
        authorize compensation, :breakdown?
        BreakdownResponder.new(self, compensation.employee, compensation).respond(requested_format)
      end

      private

      def find_compensation = policy_scope(Compensation).includes(:employee, :salary_structure).find(params[:id])

      def create_params
        params.require(:compensation).permit(:annual_ctc, :currency, :effective_from, :salary_structure_id)
      end

      def update_params
        params.require(:compensation).permit(:annual_ctc, :currency, :effective_from, :salary_structure_id, :status,
                                             :approved_by_id, :approved_at, :employee_id, :created_by_id)
      end
    end
  end
end
