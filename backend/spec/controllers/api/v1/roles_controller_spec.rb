require "rails_helper"

RSpec.describe Api::V1::RolesController do
  def permission(key) = Permission.new(key:)

  let(:role) { Role.new(id: 4, key: "hr_manager", name: "HR Manager", description: "People team") }
  let(:relation) { chain_double([ role ]) }

  before do
    sign_in
    permit_all!(scope_result: relation)
    allow(AuditLogger).to receive(:log)
    allow(role).to receive(:permissions).and_return([ permission("users.manage"), permission("employees.read") ])
  end

  describe "GET #index" do
    it "renders the scoped roles by name with sorted permission keys, plus the permission catalogue" do
      get :index

      expect(controller).to have_received(:authorize).with(Role)
      expect(relation).to have_received(:includes).with(:permissions)
      expect(relation).to have_received(:order).with(:name)
      expect(json["data"]).to eq([ { "id" => 4, "key" => "hr_manager", "name" => "HR Manager", "description" => "People team",
                                     "permissions" => %w[employees.read users.manage] } ])
      expect(json["permissions"].size).to eq(AccessControl::Matrix::PERMISSIONS.size)
      expect(json["permissions"].first.keys).to eq(%w[key description])
    end
  end

  describe "GET #show" do
    it "renders the role found in the policy scope" do
      allow(relation).to receive(:find).with("4").and_return(role)

      get :show, params: { id: 4 }

      expect(controller).to have_received(:authorize).with(role)
      expect(json).to include("key" => "hr_manager", "permissions" => %w[employees.read users.manage])
    end

    it "returns 404 outside the scope" do
      allow(relation).to receive(:find).and_raise(ActiveRecord::RecordNotFound)

      get :show, params: { id: 99 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "PATCH #update" do
    before do
      allow(relation).to receive(:find).with("4").and_return(role)
      allow(role).to receive(:reload).and_return(role)
      allow(role).to receive(:permissions=) { |perms| allow(role).to receive(:permissions).and_return(perms) }
    end

    def stub_permissions(keys)
      allow(Permission).to receive(:where).with(key: keys).and_return(keys.map { |k| permission(k) })
    end

    it "replaces the role's permissions (deduplicated), audits before/after and renders the reloaded role" do
      stub_permissions(%w[salaries.read employees.read])

      patch :update, params: { id: 4, permission_keys: %w[salaries.read employees.read salaries.read] }

      expect(role).to have_received(:permissions=).with(contain_exactly(have_attributes(key: "salaries.read"),
                                                                       have_attributes(key: "employees.read")))
      expect(AuditLogger).to have_received(:log).with(
        action: "role.permissions.update", resource: role,
        metadata: { before: %w[employees.read users.manage], after: %w[employees.read salaries.read] }
      )
      expect(response).to have_http_status(:ok)
      expect(json["permissions"]).to eq(%w[employees.read salaries.read])
    end

    it "rejects unknown permission keys" do
      allow(Permission).to receive(:where).and_return([ permission("employees.read") ])

      patch :update, params: { id: 4, permission_keys: %w[employees.read made.up] }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Unknown permissions", "details" => [ "made.up" ])
      expect(role).not_to have_received(:permissions=)
    end

    it "refuses to strip the super admin of role and user management" do
      role.assign_attributes(key: "super_admin", name: "Super Admin")
      stub_permissions(%w[roles.manage])

      patch :update, params: { id: 4, permission_keys: %w[roles.manage] }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Super Admin must keep users.manage")
      expect(role).not_to have_received(:permissions=)
    end

    it "lets the super admin keep its protected permissions" do
      role.key = "super_admin"
      stub_permissions(%w[roles.manage users.manage])

      patch :update, params: { id: 4, permission_keys: %w[roles.manage users.manage] }

      expect(response).to have_http_status(:ok)
    end

    it "returns 400 without permission_keys" do
      patch :update, params: { id: 4 }

      expect(response).to have_http_status(:bad_request)
    end

    it "returns 403 when the policy refuses" do
      forbid!(query: "update?")

      patch :update, params: { id: 4, permission_keys: %w[employees.read] }

      expect(response).to have_http_status(:forbidden)
    end
  end
end
