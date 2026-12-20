# frozen_string_literal: true

module Api
  module V1
    class UsersController < BaseController
      def index
        users = policy_scope(User).includes(:roles, access_scopes: :department).order(:name)
        authorize User
        render json: { data: users.map { |u| serialize(u) } }
      end

      def show
        user = find_user
        authorize user
        render json: serialize(user)
      end

      def create
        authorize User
        user = User.create!(params.require(:user).permit(:name, :email, :password, :active))
        AuditLogger.log(action: "user.create", resource: user, metadata: { email: user.email })
        render json: serialize(user), status: :created
      end

      def update
        user = find_user
        authorize user
        user.update!(params.require(:user).permit(:name, :email, :password, :active))
        AuditLogger.log(action: "user.update", resource: user,
                        metadata: { changes: user.saved_changes.except("password_digest", "updated_at").keys })
        render json: serialize(user)
      end

      def destroy
        user = find_user
        authorize user
        user.destroy!
        AuditLogger.log(action: "user.destroy", resource: user, metadata: { email: user.email })
        head :no_content
      end

      # PUT /users/:id/roles { role_keys: [...] }
      def roles
        user = find_user
        roles = Role.includes(:permissions).where(key: Array(params.require(:role_keys)))
        raise ActiveRecord::RecordNotFound if roles.size != Array(params[:role_keys]).uniq.size

        authorize user, :update?
        unless policy(user).assign_roles?(roles)
          raise Pundit::NotAuthorizedError.new(query: "assign_roles?", record: user, policy: policy(user))
        end

        before = user.roles.pluck(:key).sort
        user.roles = roles
        AuditLogger.log(action: "user.roles.update", resource: user, metadata: { before:, after: roles.map(&:key).sort })
        render json: serialize(user.reload)
      end

      # PUT /users/:id/access_scopes { access_scopes: [{scope_type:, department_id:|country_code:}] }
      def access_scopes
        user = find_user
        authorize user, :update?
        entries = params.require(:access_scopes).map { |s| s.permit(:scope_type, :department_id, :country_code).to_h }
        before = scope_summary(user)
        User.transaction do
          user.access_scopes.destroy_all
          entries.each { |attrs| user.access_scopes.create!(attrs) }
        end
        user.reload
        AuditLogger.log(action: "user.access_scopes.update", resource: user,
                        metadata: { before:, after: scope_summary(user) })
        render json: serialize(user)
      end

      private

      def find_user = policy_scope(User).find(params[:id])

      def scope_summary(user)
        user.access_scopes.map { |s| s.department? ? "department:#{s.department_id}" : "country:#{s.country_code}" }.sort
      end

      def serialize(user)
        {
          id: user.id, name: user.name, email: user.email, active: user.active,
          roles: user.roles.map { |r| { key: r.key, name: r.name } },
          access_scopes: user.access_scopes.map do |s|
            { id: s.id, scope_type: s.scope_type, department_id: s.department_id,
              department_name: s.department&.name, country_code: s.country_code }
          end
        }
      end
    end
  end
end
