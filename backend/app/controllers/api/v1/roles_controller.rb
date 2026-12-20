# frozen_string_literal: true

module Api
  module V1
    class RolesController < BaseController
      # Roles that must keep these permissions so the system can't be locked out.
      PROTECTED = { "super_admin" => %w[roles.manage users.manage] }.freeze

      def index
        roles = policy_scope(Role).includes(:permissions).order(:name)
        authorize Role
        render json: {
          data: roles.map { |r| serialize(r) },
          permissions: AccessControl::Matrix::PERMISSIONS.map { |key, description| { key:, description: } }
        }
      end

      def show
        role = policy_scope(Role).find(params[:id])
        authorize role
        render json: serialize(role)
      end

      # PATCH /roles/:id { permission_keys: [...] }
      def update
        role = policy_scope(Role).find(params[:id])
        authorize role
        keys = Array(params.require(:permission_keys)).map(&:to_s).uniq
        permissions = Permission.where(key: keys)
        if permissions.size != keys.size
          return render json: { error: "Unknown permissions", details: keys - permissions.pluck(:key) }, status: :unprocessable_content
        end
        missing = PROTECTED.fetch(role.key, []) - keys
        if missing.any?
          return render json: { error: "#{role.name} must keep #{missing.join(', ')}" }, status: :unprocessable_content
        end

        before = role.permissions.pluck(:key).sort
        role.permissions = permissions
        AuditLogger.log(action: "role.permissions.update", resource: role, metadata: { before:, after: keys.sort })
        render json: serialize(role.reload)
      end

      private

      def serialize(role)
        { id: role.id, key: role.key, name: role.name, description: role.description,
          permissions: role.permissions.map(&:key).sort }
      end
    end
  end
end
