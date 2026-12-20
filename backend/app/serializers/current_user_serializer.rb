# frozen_string_literal: true

class CurrentUserSerializer
  def initialize(user) = @user = user

  def as_json(*)
    resolver = @user.access_scope_resolver
    {
      id: @user.id,
      name: @user.name,
      email: @user.email,
      roles: @user.roles.order(:name).map { |r| { key: r.key, name: r.name } },
      permissions: @user.permission_keys.to_a.sort,
      org_wide: @user.org_wide?,
      access_scopes: {
        departments: Department.where(id: resolver.department_ids).order(:name).map { |d| { id: d.id, name: d.name, code: d.code } },
        countries: resolver.country_codes.sort
      },
      employee: @user.employee && EmployeeSerializer.new(@user.employee, viewer: @user).as_json
    }
  end
end
