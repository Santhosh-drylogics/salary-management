# frozen_string_literal: true

module Api
  module V1
    class DesignationsController < BaseController
      def index
        records = policy_scope(Designation).order(:id)
        authorize Designation
        render json: { data: records.map { |r| serialize(r) } }
      end

      def show
        record = policy_scope(Designation).find(params[:id])
        authorize record
        render json: serialize(record)
      end

      def create
        authorize Designation
        record = Designation.create!(permitted)
        AuditLogger.log(action: "designation.create", resource: record, metadata: { attributes: permitted.to_h })
        render json: serialize(record), status: :created
      end

      def update
        record = policy_scope(Designation).find(params[:id])
        authorize record
        record.update!(permitted)
        AuditLogger.log(action: "designation.update", resource: record, metadata: { changes: record.saved_changes.except("updated_at") })
        render json: serialize(record)
      end

      def destroy
        record = policy_scope(Designation).find(params[:id])
        authorize record
        unless record.destroy
          return render json: { error: "Cannot delete", details: record.errors.to_hash }, status: :unprocessable_content
        end
        AuditLogger.log(action: "designation.destroy", resource: record)
        head :no_content
      end

      private

      def permitted = params.require(:designation).permit(:name, :department_id, :level, :description, :active)

      def serialize(r) = r.as_json(except: %w[created_at updated_at])
    end
  end
end
