import type { CurrentUser, Permission } from '../types'

export function makeUser(roleName: string, permissions: Permission[], overrides: Partial<CurrentUser> = {}): CurrentUser {
  return {
    id: 1,
    name: `${roleName} User`,
    email: 'user@example.com',
    roles: [{ key: roleName.toLowerCase().replace(/ /g, '_'), name: roleName }],
    permissions,
    org_wide: permissions.includes('organization.access_all'),
    access_scopes: { departments: [], countries: [] },
    ...overrides,
  }
}

// Mirrors backend AccessControl::Matrix v2 for the roles under test.
export const FINANCE = makeUser('Finance Manager', [
  'employees.read', 'employees.pii.read', 'salaries.read', 'audit_logs.read',
  'tax_declarations.read', 'payroll.read', 'payroll.approve', 'organization.access_all',
])
export const AUDITOR = makeUser('Auditor', [
  'employees.read', 'salaries.read', 'audit_logs.read', 'tax_declarations.read', 'payroll.read', 'organization.access_all',
])
export const HR_EXEC = makeUser('HR Executive', [
  'employees.read', 'employees.create', 'employees.update', 'salaries.read', 'tax_declarations.read', 'payroll.read', 'payroll.inputs',
])
const ALL: Permission[] = [
  'employees.read', 'employees.create', 'employees.update', 'employees.delete', 'employees.pii.read',
  'salaries.read', 'salaries.create', 'salaries.update', 'salaries.approve',
  'departments.manage', 'designations.manage', 'salary_structures.manage', 'salary_components.manage',
  'statutory_settings.manage', 'tax_declarations.read', 'tax_declarations.manage',
  'payroll.read', 'payroll.inputs', 'payroll.prepare', 'payroll.approve',
  'audit_logs.read', 'users.manage', 'roles.manage', 'organization.access_all',
]
export const SUPER_ADMIN = makeUser('Super Admin', ALL)
export const HR_ADMIN = makeUser('HR Admin', ALL.filter((p) => p !== 'roles.manage' && p !== 'payroll.approve'))
