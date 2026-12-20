# frozen_string_literal: true

module Api
  module V1
    class SalaryStructuresController < BaseController
      def index
        records = policy_scope(SalaryStructure).includes(structure_components: %i[salary_component base_component])
                                               .order(:country_code, :name, version: :desc)
        records = records.where(active: true) if params[:active] == "true"
        authorize SalaryStructure
        render json: { data: records.map { |r| SalaryStructureSerializer.new(r).as_json } }
      end

      def show
        record = find
        authorize record
        render json: SalaryStructureSerializer.new(record).as_json
      end

      def create
        authorize SalaryStructure
        record = SalaryStructures::Save.call(actor: current_user, attributes: permitted)
        render json: SalaryStructureSerializer.new(record).as_json, status: :created
      end

      # Editing a structure in use creates a new version (returned here).
      def update
        record = find
        authorize record
        saved = SalaryStructures::Save.call(actor: current_user, structure: record, attributes: permitted)
        render json: SalaryStructureSerializer.new(saved).as_json, status: saved.id == record.id ? :ok : :created
      end

      def destroy
        record = find
        authorize record
        unless record.destroy
          return render json: { error: "Cannot delete", details: record.errors.to_hash }, status: :unprocessable_content
        end
        AuditLogger.log(action: "salary_structure.destroy", resource: record)
        head :no_content
      end

      # Breakdown for a sample CTC with unsaved rules (live editor preview).
      def preview
        authorize SalaryStructure, :preview?
        attrs = permitted.to_h.deep_symbolize_keys
        structure = SalaryStructure.new(attrs.slice(:name, :country_code, :ctc_includes_employer_contributions).merge(name: attrs[:name].presence || "Preview"))
        Array(attrs[:components]).each_with_index do |rule, i|
          structure.structure_components.build(salary_component_id: rule[:salary_component_id], calc_type: rule[:calc_type],
                                               value: rule[:value] || 0, base_component_id: rule[:base_component_id].presence, position: i)
        end
        unless structure.valid?
          return render json: { error: "Validation failed", details: structure.errors.to_hash }, status: :unprocessable_content
        end

        employee = Employee.new(work_state: params[:work_state].presence, tax_regime: params[:tax_regime].presence || "new",
                                pf_opted_out: false, department: Department.new(name: "-"), designation: Designation.new(name: "-"))
        statement = Breakdowns::Statement.call(employee:, annual_ctc: BigDecimal(params.require(:annual_ctc).to_s), structure:)
        render json: StatementSerializer.new(statement).as_json
      rescue ArgumentError
        render_error(:bad_request, "annual_ctc must be a number")
      end

      private

      def find = policy_scope(SalaryStructure).includes(structure_components: %i[salary_component base_component]).find(params[:id])

      def permitted
        params.require(:salary_structure).permit(:name, :country_code, :description, :active, :ctc_includes_employer_contributions,
                                                 components: %i[salary_component_id calc_type value base_component_id])
      end
    end
  end
end
