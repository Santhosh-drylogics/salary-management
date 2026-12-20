# frozen_string_literal: true

module AccessControl
  # Single source of truth for permissions and the default role → permission
  # matrix. Used by the seeder, specs and docs/ARCHITECTURE.md. Role
  # permissions can still be changed at runtime through the roles API; the
  # seeder only restores these defaults when run.
  module Matrix
    ORG_WIDE = "organization.access_all"

    PERMISSIONS = {
      "employees.read" => "View employee records within scope",
      "employees.create" => "Create employee records within scope",
      "employees.update" => "Update employee records within scope",
      "employees.delete" => "Delete employee records within scope",
      "employees.pii.read" => "See full PAN and bank account numbers (masked otherwise)",
      "salaries.read" => "View compensation (CTC) and salary breakdowns within scope",
      "salaries.create" => "Propose compensation revisions within scope",
      "salaries.update" => "Edit pending compensation revisions within scope",
      "salaries.approve" => "Approve pending compensation revisions within scope",
      "departments.manage" => "Create, update and delete departments",
      "designations.manage" => "Create, update and delete designations",
      "salary_structures.manage" => "Create, update and delete salary structures",
      "salary_components.manage" => "Manage the salary component master list",
      "statutory_settings.manage" => "Create and activate statutory rule sets (PF, ESI, PT, income tax)",
      "tax_declarations.read" => "View employees' tax regime and declarations within scope",
      "tax_declarations.manage" => "Enter employees' tax regime and declarations within scope",
      "payroll.read" => "View payroll runs and entries (entries within scope)",
      "payroll.inputs" => "Enter loss-of-pay days and one-off items within scope",
      "payroll.prepare" => "Create and compute payroll runs (needs organization-wide access)",
      "payroll.approve" => "Approve and lock payroll runs (needs organization-wide access; not the preparer)",
      "audit_logs.read" => "View the audit log",
      "users.manage" => "Manage users, their roles and access scopes",
      "roles.manage" => "Manage roles and role-permission mappings",
      ORG_WIDE => "Bypass department/country scoping (organization-wide access)"
    }.freeze

    ALL = PERMISSIONS.keys.freeze

    ROLES = {
      "super_admin" => { name: "Super Admin", description: "Full access to everything, organization-wide" },
      "hr_admin" => { name: "HR Admin", description: "Administers HR data and users organization-wide" },
      "hr_manager" => { name: "HR Manager", description: "Manages employees, compensation and payroll inputs within scope" },
      "hr_executive" => { name: "HR Executive", description: "Maintains employee records within scope" },
      "finance_manager" => { name: "Finance Manager", description: "Approves payroll runs; otherwise read-only, organization-wide" },
      "department_head" => { name: "Department Head", description: "Read-only view of own department" },
      "auditor" => { name: "Auditor", description: "Read-only access organization-wide, including audit log" }
    }.freeze

    # v2 (Phase 1): payroll permissions. HR prepares, Finance approves (maker ≠
    # checker by role); Finance becomes organization-wide because a payroll
    # run covers the whole company, but its only write permission is approval.
    ROLE_PERMISSIONS = {
      "super_admin" => ALL,
      "hr_admin" => ALL - %w[roles.manage payroll.approve],
      "hr_manager" => %w[
        employees.read employees.create employees.update
        salaries.read salaries.create salaries.update salaries.approve
        tax_declarations.read tax_declarations.manage payroll.read payroll.inputs
      ],
      "hr_executive" => %w[
        employees.read employees.create employees.update salaries.read
        tax_declarations.read payroll.read payroll.inputs
      ],
      "finance_manager" => [
        "employees.read", "employees.pii.read", "salaries.read", "audit_logs.read",
        "tax_declarations.read", "payroll.read", "payroll.approve", ORG_WIDE
      ],
      "department_head" => %w[employees.read salaries.read payroll.read],
      "auditor" => [ "employees.read", "salaries.read", "audit_logs.read", "tax_declarations.read", "payroll.read", ORG_WIDE ]
    }.transform_values(&:freeze).freeze
  end
end
