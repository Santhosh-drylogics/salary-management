# frozen_string_literal: true

module Api
  module V1
    # Index/show/create/update/destroy for plain reference data (departments,
    # designations, salary components): policy-scoped lookups, Pundit checks,
    # audit entries named "<model>.<action>", and a refused delete as 422.
    #
    #   class DepartmentsController < BaseController
    #     include ReferenceCrud
    #     reference_data Department, permit: %i[name code]
    #   end
    #
    # Override `list`, `serialize` or `destroy_refusal` for what differs.
    module ReferenceCrud
      extend ActiveSupport::Concern

      class_methods do
        attr_reader :reference_model, :reference_permit

        def reference_data(model, permit:)
          @reference_model = model
          @reference_permit = permit
        end
      end

      def index
        records = list(policy_scope(reference_model))
        authorize reference_model
        render json: { data: records.map { |r| serialize(r) } }
      end

      def show
        record = find_record
        authorize record
        render json: serialize(record)
      end

      def create
        authorize reference_model
        record = reference_model.create!(permitted)
        audit("create", record, attributes: permitted.to_h)
        render json: serialize(record), status: :created
      end

      def update
        record = find_record
        authorize record
        record.update!(permitted)
        audit("update", record, changes: record.saved_changes.except("updated_at"))
        render json: serialize(record)
      end

      def destroy
        record = find_record
        authorize record
        if (details = destroy_refusal(record))
          return render json: { error: "Cannot delete", details: }, status: :unprocessable_content
        end
        audit("destroy", record)
        head :no_content
      end

      private

      def reference_model = self.class.reference_model

      def list(scope) = scope.order(:id)

      def find_record = policy_scope(reference_model).find(params[:id])

      def permitted = params.require(reference_model.model_name.param_key).permit(*self.class.reference_permit)

      def serialize(record) = record.as_json(except: %w[created_at updated_at])

      # The errors to report when the record may not be deleted, or nil once it is.
      def destroy_refusal(record) = record.destroy ? nil : record.errors.to_hash

      def audit(verb, record, metadata = nil)
        AuditLogger.log(action: "#{reference_model.model_name.singular}.#{verb}", resource: record, **({ metadata: } if metadata))
      end
    end
  end
end
