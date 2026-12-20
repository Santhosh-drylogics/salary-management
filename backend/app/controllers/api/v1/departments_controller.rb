# frozen_string_literal: true

module Api
  module V1
    class DepartmentsController < BaseController
      def index
        records = policy_scope(Department).order(:id)
        authorize Department
        render json: { data: records.map { |r| serialize(r) } }
      end

      def show
        record = policy_scope(Department).find(params[:id])
        authorize record
        render json: serialize(record)
      end

      def create
        authorize Department
        record = Department.create!(permitted)
        AuditLogger.log(action: "department.create", resource: record, metadata: { attributes: permitted.to_h })
        render json: serialize(record), status: :created
      end

      def update
        record = policy_scope(Department).find(params[:id])
        authorize record
        record.update!(permitted)
        AuditLogger.log(action: "department.update", resource: record, metadata: { changes: record.saved_changes.except("updated_at") })
        render json: serialize(record)
      end

      def destroy
        record = policy_scope(Department).find(params[:id])
        authorize record
        unless record.destroy
          return render json: { error: "Cannot delete", details: record.errors.to_hash }, status: :unprocessable_content
        end
        AuditLogger.log(action: "department.destroy", resource: record)
        head :no_content
      end

      private

      def permitted = params.require(:department).permit(:name, :code)

      def serialize(r) = r.as_json(except: %w[created_at updated_at])
    end
  end
end
