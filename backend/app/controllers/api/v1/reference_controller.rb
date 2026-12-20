# frozen_string_literal: true

module Api
  module V1
    # Fixed reference lists the frontend shows in pickers, served from the one
    # definition the backend validates against. Public data for any signed-in
    # user, so there is nothing to authorize or audit.
    class ReferenceController < BaseController
      skip_after_action :verify_authorized

      def indian_states
        render json: { data: India::STATES.map { |code, name| { code:, name: } } }
      end
    end
  end
end
