# frozen_string_literal: true

module Api
  module V1
    # All figures are computed from policy-scoped relations (see DashboardOverview), so a scoped
    # user's dashboard only reflects employees they are allowed to see.
    class DashboardController < BaseController
      def show
        authorize :dashboard, :show?
        render json: DashboardOverview.new(current_user).as_json
      end
    end
  end
end
