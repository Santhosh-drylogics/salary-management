# frozen_string_literal: true

module Api
  module V1
    class TaxDeclarationsController < BaseController
      def index
        employee = policy_scope(Employee).find(params[:employee_id])
        records = policy_scope(TaxDeclaration).where(employee:).order(financial_year: :desc)
        authorize TaxDeclaration
        render json: { data: records.map { |r| serialize(r) }, categories: categories }
      end

      # PUT /employees/:employee_id/tax_declarations/:financial_year
      def update
        employee = policy_scope(Employee).find(params[:employee_id])
        fy = params[:id].to_s
        unless fy.match?(/\A\d{4}-\d{2}\z/)
          skip_authorization # nothing to authorize: the request is malformed
          return render_error(:bad_request, "financial year must look like 2026-27")
        end

        declaration = TaxDeclaration.find_by(employee:, financial_year: fy) || TaxDeclaration.new(employee:, financial_year: fy)
        authorize declaration, declaration.persisted? ? :update? : :create?
        saved = TaxDeclarations::Save.call(actor: current_user, employee:, financial_year: fy, attributes: permitted)
        render json: serialize(saved)
      end

      private

      def permitted
        p = params.require(:tax_declaration)
        out = p.permit(:regime, :monthly_rent, :metro_city)
        out[:items] = p[:items].respond_to?(:to_unsafe_h) ? p[:items].to_unsafe_h : {} if p.key?(:items)
        out
      end

      # Categories of the requested FY's rule set (?financial_year=2027-28), else today's.
      def categories
        fy = params[:financial_year].to_s
        date = fy.match?(/\A\d{4}-\d{2}\z/) ? India.fy_start(fy) : Date.current
        rule_set = PayrollSettings.rule_set_for(date)
        rule_set ? rule_set.params.dig("income_tax", "declaration_categories") : {}
      end

      def serialize(r)
        { id: r.id, employee_id: r.employee_id, financial_year: r.financial_year, regime: r.regime, items: r.items,
          monthly_rent: r.monthly_rent.to_s, metro_city: r.metro_city, updated_at: r.updated_at,
          entered_by: r.entered_by&.slice(:id, :name) }
      end
    end
  end
end
