# frozen_string_literal: true

module Api
  module V1
    # Every API controller inherits authentication, Pundit authorization and
    # the verify_* guards from here. Any action that forgets to call
    # `authorize` / `policy_scope` raises in development and test, so new
    # endpoints cannot silently skip authorization.
    class BaseController < ApplicationController
      include Pundit::Authorization
      include Pagination

      before_action :set_request_context
      before_action :authenticate!
      after_action :verify_authorized, unless: :index_action?
      after_action :verify_policy_scoped, if: :index_action?

      rescue_from Pundit::NotAuthorizedError, with: :forbidden
      rescue_from ActiveRecord::RecordNotFound, with: :not_found
      rescue_from ActiveRecord::RecordInvalid, with: :unprocessable
      rescue_from ActionController::ParameterMissing, with: :bad_request
      rescue_from ApplicationService::Invalid, Payroll::Error, with: :business_rule
      rescue_from ActiveRecord::StatementInvalid, with: :locked_record

      SESSION_COOKIE = :sa_session
      CSRF_HEADER = "X-Requested-With"

      attr_reader :current_user

      private

      def set_request_context
        Current.ip_address = request.remote_ip
        Current.request_id = request.request_id
      end

      # The session token lives in an httpOnly, SameSite=Strict cookie that
      # JavaScript can't read. State-changing requests must also carry the
      # X-Requested-With header, which a cross-site form can't set.
      def authenticate!
        @session = Session.find_live(cookies.encrypted[SESSION_COOKIE])
        @current_user = @session.user if @session&.user&.active?
        return render_error(:unauthorized, "Authentication required") unless @current_user
        return render_error(:forbidden, "Missing #{CSRF_HEADER} header") unless csrf_safe?

        @session.touch_last_seen!
        Current.user = @current_user
      end

      def csrf_safe? = request.get? || request.head? || request.headers[CSRF_HEADER].present?

      def start_session!(user)
        session, token = Session.start!(user, ip_address: request.remote_ip, user_agent: request.user_agent)
        cookies.encrypted[SESSION_COOKIE] = {
          value: token, httponly: true, same_site: :strict, secure: Rails.env.production?, expires: Session::TTL.from_now
        }
        session
      end

      def end_session!
        @session&.destroy
        cookies.delete(SESSION_COOKIE)
      end

      def pundit_user = current_user

      def index_action? = action_name == "index"

      def forbidden(error)
        unless error.is_a?(ApplicationService::AuditedNotAuthorizedError)
          AuditLogger.denied(
            action: "#{controller_name}.#{action_name}",
            actor: current_user,
            resource: error.try(:record).try(:persisted?) ? error.record : nil,
            metadata: { query: error.try(:query).to_s, path: request.path, method: request.method }
          )
        end
        render_error(:forbidden, "You are not authorized to perform this action")
      end

      def not_found(_error = nil) = render_error(:not_found, "Not found")

      def unprocessable(error)
        render json: { error: "Validation failed", details: error.record.errors.to_hash }, status: :unprocessable_content
      end

      def bad_request(error) = render_error(:bad_request, error.message)

      def business_rule(error) = render_error(:unprocessable_content, error.message)

      # Raised by the database trigger that protects approved payroll runs.
      def locked_record(error)
        raise error unless error.message.include?("is approved and locked")

        render_error(:forbidden, "This payroll run is approved and locked")
      end

      def render_error(status, message) = render(json: { error: message }, status:)
    end
  end
end
