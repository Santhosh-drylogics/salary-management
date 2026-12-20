# frozen_string_literal: true

module Api
  module V1
    # Sign in / sign out. Sign-in attempts are rate limited per IP address.
    class SessionsController < BaseController
      LIMITER_STORE = ActiveSupport::Cache::MemoryStore.new

      skip_before_action :authenticate!, only: :create
      skip_after_action :verify_authorized
      rate_limit to: 5, within: 1.minute, only: :create, store: LIMITER_STORE,
                 with: -> { render_error(:too_many_requests, "Too many sign-in attempts; try again in a minute") }

      def create
        user = User.find_by(email: params.require(:email).to_s.strip.downcase, active: true)
        if user&.authenticate(params.require(:password).to_s)
          start_session!(user)
          AuditLogger.log(action: "session.create", actor: user, resource: user)
          render json: { user: CurrentUserSerializer.new(user).as_json }, status: :created
        else
          AuditLogger.denied(action: "session.create", actor: nil, metadata: { email: params[:email].to_s })
          render_error(:unauthorized, "Invalid email or password")
        end
      end

      # Sign out this browser.
      def destroy
        AuditLogger.log(action: "session.destroy", actor: current_user, resource: current_user)
        end_session!
        head :no_content
      end

      # Sign out everywhere: revokes every session of the current user.
      def destroy_all
        count = current_user.sessions.delete_all
        cookies.delete(SESSION_COOKIE)
        AuditLogger.log(action: "session.destroy_all", actor: current_user, resource: current_user, metadata: { sessions: count })
        head :no_content
      end
    end
  end
end
