# frozen_string_literal: true

module Api
  module V1
    class SalaryComponentsController < BaseController
      def index
        records = policy_scope(SalaryComponent).ordered
        authorize SalaryComponent
        render json: { data: records.map { |r| serialize(r) } }
      end

      def show
        record = find
        authorize record
        render json: serialize(record)
      end

      def create
        authorize SalaryComponent
        record = SalaryComponent.create!(permitted)
        AuditLogger.log(action: "salary_component.create", resource: record, metadata: { attributes: permitted.to_h })
        render json: serialize(record), status: :created
      end

      def update
        record = find
        authorize record
        record.update!(permitted)
        AuditLogger.log(action: "salary_component.update", resource: record, metadata: { changes: record.saved_changes.except("updated_at") })
        render json: serialize(record)
      end

      def destroy
        record = find
        authorize record
        if record.statutory? || !record.destroy
          details = record.statutory? ? { base: [ "statutory components can't be deleted" ] } : record.errors.to_hash
          return render json: { error: "Cannot delete", details: }, status: :unprocessable_content
        end
        AuditLogger.log(action: "salary_component.destroy", resource: record)
        head :no_content
      end

      private

      def find = policy_scope(SalaryComponent).find(params[:id])

      def permitted
        params.require(:salary_component).permit(:code, :name, :kind, :taxable, :prorate_on_lop, :pf_wage, :esi_wage,
                                                 :display_order, :active)
      end

      def serialize(r)
        r.as_json(except: %w[created_at updated_at]).merge("in_use" => r.structure_components.exists?)
      end
    end
  end
end
