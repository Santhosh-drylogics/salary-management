# frozen_string_literal: true

module Api
  module V1
    class SalaryComponentsController < BaseController
      include ReferenceCrud
      reference_data SalaryComponent, permit: %i[code name kind taxable prorate_on_lop pf_wage esi_wage display_order active]

      private

      def list(scope) = scope.ordered

      def serialize(record) = super.merge("in_use" => record.structure_components.exists?)

      def destroy_refusal(record)
        return { base: [ "statutory components can't be deleted" ] } if record.statutory?

        super
      end
    end
  end
end
