require "rails_helper"

RSpec.describe "User and role administration" do
  let(:hr_admin) { create(:user, :hr_admin) }
  let(:super_admin) { create(:user, :super_admin) }
  let(:target) { create(:user) }
  let(:dept) { create(:department) }

  it "lets HR Admin assign permitted roles and scopes, with audit entries" do
    put "/api/v1/users/#{target.id}/roles", params: { role_keys: %w[hr_manager] }, headers: auth_headers(hr_admin)
    expect(response).to have_http_status(:ok)
    put "/api/v1/users/#{target.id}/access_scopes", headers: auth_headers(hr_admin), as: :json,
      params: { access_scopes: [ { scope_type: "department", department_id: dept.id }, { scope_type: "country", country_code: "in" } ] }
    expect(response).to have_http_status(:ok)
    expect(json["access_scopes"].map { _1["country_code"] }).to include("IN")
    expect(AuditLog.where(action: %w[user.roles.update user.access_scopes.update], resource_id: target.id).count).to eq(2)
  end

  it "prevents privilege escalation to Super Admin by HR Admin" do
    put "/api/v1/users/#{hr_admin.id}/roles", params: { role_keys: %w[super_admin] }, headers: auth_headers(hr_admin)
    expect(response).to have_http_status(:forbidden)
    expect(hr_admin.reload.roles.pluck(:key)).to eq([ "hr_admin" ])
  end

  it "lets only roles.manage holders change role permissions" do
    role = Role.find_by!(key: "department_head")
    patch "/api/v1/roles/#{role.id}", params: { permission_keys: %w[employees.read] }, headers: auth_headers(hr_admin)
    expect(response).to have_http_status(:forbidden)

    patch "/api/v1/roles/#{role.id}", params: { permission_keys: %w[employees.read] }, headers: auth_headers(super_admin)
    expect(response).to have_http_status(:ok)
    expect(role.reload.permissions.pluck(:key)).to eq([ "employees.read" ])
  ensure
    AccessControl::Seeder.call
  end

  it "refuses to strip roles.manage from Super Admin" do
    role = Role.find_by!(key: "super_admin")
    patch "/api/v1/roles/#{role.id}", params: { permission_keys: %w[employees.read] }, headers: auth_headers(super_admin)
    expect(response).to have_http_status(:unprocessable_content)
  end
end
