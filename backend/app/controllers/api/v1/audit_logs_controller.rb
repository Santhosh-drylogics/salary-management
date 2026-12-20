# frozen_string_literal: true

module Api
  module V1
    class AuditLogsController < BaseController
      def index
        logs = policy_scope(AuditLog).includes(:user).order(created_at: :desc, id: :desc)
        authorize AuditLog
        logs = logs.where(outcome: params[:outcome]) if params[:outcome].present?
        logs = logs.where(action: params[:action_name]) if params[:action_name].present?
        logs = logs.where(user_id: params[:user_id]) if params[:user_id].present?
        records, meta = paginate(logs, default_per_page: 50)
        render json: { data: records.map { |l| serialize(l) }, meta: }
      end

      private

      def serialize(log)
        log.as_json(only: %w[id action outcome resource_type resource_id metadata ip_address created_at])
           .merge(user: log.user && { id: log.user.id, name: log.user.name, email: log.user.email })
      end
    end
  end
end
