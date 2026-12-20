# frozen_string_literal: true

module Api
  module V1
    class AuditLogsController < BaseController
      MAX_PER_PAGE = 100

      def index
        logs = policy_scope(AuditLog).includes(:user).order(created_at: :desc, id: :desc)
        authorize AuditLog
        logs = logs.where(outcome: params[:outcome]) if params[:outcome].present?
        logs = logs.where(action: params[:action_name]) if params[:action_name].present?
        logs = logs.where(user_id: params[:user_id]) if params[:user_id].present?
        page = [ params.fetch(:page, 1).to_i, 1 ].max
        per_page = params.fetch(:per_page, 50).to_i.clamp(1, MAX_PER_PAGE)
        total = logs.count
        render json: {
          data: logs.offset((page - 1) * per_page).limit(per_page).map { |l| serialize(l) },
          meta: { page:, per_page:, total: }
        }
      end

      private

      def serialize(log)
        log.as_json(only: %w[id action outcome resource_type resource_id metadata ip_address created_at])
           .merge(user: log.user && { id: log.user.id, name: log.user.name, email: log.user.email })
      end
    end
  end
end
