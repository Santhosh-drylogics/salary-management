# frozen_string_literal: true

module Api
  module V1
    # The authenticated current-user API. The frontend derives navigation and
    # visible actions from this response; the backend still enforces every
    # permission independently.
    class MeController < BaseController
      skip_after_action :verify_authorized

      def show
        render json: CurrentUserSerializer.new(current_user).as_json
      end
    end
  end
end
