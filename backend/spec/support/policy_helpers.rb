# Pure-spec helpers for policies, serializers and jobs (no SQL).
module PolicyHelpers
  # A build_stubbed user holding the default permissions of `roles` (from
  # AccessControl::Matrix, a pure constant) plus `permissions`, with its
  # department/country access scopes held in memory. User#permission?,
  # #org_wide? and AccessControl::ScopeResolver then run for real, without
  # touching the database.
  def stub_user(*roles, permissions: [], departments: [], countries: [], **attrs)
    user = build_stubbed(:user, **attrs)
    keys = roles.flat_map { |role| AccessControl::Matrix::ROLE_PERMISSIONS.fetch(role.to_s) } + permissions
    allow(user).to receive(:permission_keys).and_return(keys.to_set)
    scopes = departments.map { |d| AccessScope.new(scope_type: "department", department_id: d.respond_to?(:id) ? d.id : d) } +
             countries.map { |c| AccessScope.new(scope_type: "country", country_code: c) }
    allow(user).to receive(:access_scopes).and_return(scopes)
    user
  end

  # An in-memory employee (with stubbed department and designation).
  def stub_employee(department: nil, **attrs)
    department ||= build_stubbed(:department)
    designation = build_stubbed(:designation, department:)
    build_stubbed(:employee, department:, designation:, **attrs)
  end
end

RSpec.configure do |config|
  config.include PolicyHelpers, file_path: %r{/spec/(policies|serializers|jobs)/}
end
