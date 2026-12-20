# Access-Control Architecture

> Part of the system architecture in [ARCHITECTURE.md](ARCHITECTURE.md). This document describes the
> access-control layer as built in Phase 0. Phase 1+ permission changes are listed in ARCHITECTURE.md §6.

Salary Assessment is a Rails 8.1 JSON API (`backend/`) with a React + Vite +
TypeScript single-page app (`frontend/`). This document describes how access to
employee and salary data is controlled.

## 1. Three separate concepts

| Concept | Answers | Attached to | Tables |
|---|---|---|---|
| **Role** | *What* may this user do? | `User` | `roles`, `permissions`, `user_roles`, `role_permissions` |
| **Access scope** | *To which employees* does it apply? | `User` | `access_scopes` |
| **Designation** | *What job* does this employee hold? | `Employee` | `designations` (belongs to `departments`) |

They never stand in for each other:

* A designation ("Engineering Manager", level 5) gives **no** permissions. An
  employee doesn't need a user account at all.
* A role gives permissions but doesn't say *which* records they apply to.
* A scope narrows which employees a user can see, but grants no permissions on
  its own.

## 2. Data model

```mermaid
erDiagram
  USERS ||--o{ USER_ROLES : has
  ROLES ||--o{ USER_ROLES : "assigned via"
  ROLES ||--o{ ROLE_PERMISSIONS : grants
  PERMISSIONS ||--o{ ROLE_PERMISSIONS : "granted via"
  USERS ||--o{ ACCESS_SCOPES : "limited by"
  DEPARTMENTS ||--o{ ACCESS_SCOPES : "department scope"
  DEPARTMENTS ||--o{ DESIGNATIONS : has
  DEPARTMENTS ||--o{ EMPLOYEES : employs
  DESIGNATIONS ||--o{ EMPLOYEES : "job title of"
  USERS |o--o| EMPLOYEES : "optional link"
  EMPLOYEES ||--o{ SALARIES : has
  USERS ||--o{ AUDIT_LOGS : performs
```

* `access_scopes(scope_type, department_id | country_code)`: a database
  check constraint ensures exactly one target is set, and that it matches
  `scope_type`.
* `designations(name, department_id, level, description, active)`: names are
  unique per department. The model checks that an employee's designation
  belongs to the employee's department.
* `salaries.status` is `pending` or `approved`. Approved rows can't be changed;
  a change means proposing a new salary.

## 3. Permissions and role matrix

The matrix is code: `backend/app/lib/access_control/matrix.rb`.
`AccessControl::Seeder` (run by `db:seed`) writes it to the database
idempotently. `spec/lib/access_control/matrix_spec.rb` checks that the database
matches it exactly. Users with `roles.manage` can change role permissions at
runtime from the Roles page; running the seeder again restores the defaults.

`organization.access_all` is the explicit organization-wide permission. Bypassing
scope is a permission, not something hard-coded to a role name.

| Permission | Super Admin | HR Admin | HR Manager | HR Executive | Finance Manager | Department Head | Auditor |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| employees.read | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| employees.create | ✓ | ✓ | ✓ | ✓ |  |  |  |
| employees.update | ✓ | ✓ | ✓ | ✓ |  |  |  |
| employees.delete | ✓ | ✓ |  |  |  |  |  |
| employees.pii.read | ✓ | ✓ |  |  | ✓ |  |  |
| salaries.read | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| salaries.create | ✓ | ✓ | ✓ |  |  |  |  |
| salaries.update | ✓ | ✓ | ✓ |  |  |  |  |
| salaries.approve | ✓ | ✓ | ✓ |  |  |  |  |
| departments.manage | ✓ | ✓ |  |  |  |  |  |
| designations.manage | ✓ | ✓ |  |  |  |  |  |
| salary_structures.manage | ✓ | ✓ |  |  |  |  |  |
| salary_components.manage | ✓ | ✓ |  |  |  |  |  |
| statutory_settings.manage | ✓ | ✓ |  |  |  |  |  |
| tax_declarations.read | ✓ | ✓ | ✓ | ✓ | ✓ |  | ✓ |
| tax_declarations.manage | ✓ | ✓ | ✓ |  |  |  |  |
| payroll.read | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| payroll.inputs | ✓ | ✓ | ✓ | ✓ |  |  |  |
| payroll.prepare | ✓ | ✓ |  |  |  |  |  |
| payroll.approve | ✓ |  |  |  | ✓ |  |  |
| audit_logs.read | ✓ | ✓ |  |  | ✓ |  | ✓ |
| users.manage | ✓ | ✓ |  |  |  |  |  |
| roles.manage | ✓ |  |  |  |  |  |  |
| organization.access_all | ✓ | ✓ |  |  | ✓ |  | ✓ |

A user can hold several roles. Their effective permissions are the **union** of
all their roles' permissions (`User#permission_keys`). Inactive users have no
permissions.

Roles without `organization.access_all` (HR Manager, HR Executive, Department
Head) only reach employees inside their assigned access scopes. Department Head
and Auditor have no write permissions. Finance Manager is organization-wide and
read-only except for `payroll.approve` (maker-checker: whoever computed a run
can't approve it, so Super Admin can't approve their own runs either). PAN and
bank account numbers are masked unless the viewer has `employees.pii.read`.
Payroll runs are org-wide: creating and computing needs `payroll.prepare` plus
`organization.access_all`; scoped users see only their own employees' entries
and inputs.

## 4. Scope semantics

`AccessControl::ScopeResolver` (`backend/app/lib/access_control/scope_resolver.rb`):

| User has | Visible employees |
|---|---|
| `organization.access_all` | all |
| department scopes only | employees in any of those departments |
| country scopes only | employees in any of those countries |
| both | employees matching a listed department **and** a listed country |
| no scopes, no org-wide permission | **none** (default deny) |

Salaries are scoped through their employee. The resolver gives both a relation
(`employees`, `salaries`), used for lists, search, export and dashboard, and a
single-record check (`covers?`), used for member actions and service-layer
checks.

## 5. Request flow and enforcement

```
Request
  → Api::V1::BaseController#authenticate!   (session cookie → active User, else 401)
  → controller action
      policy_scope(Employee/Compensation/PayrollEntry…) scope filter (lists, search, export, dashboard)
      policy_scope(...).find(id)           IDOR guard → 404 if out of scope
      authorize record                     Pundit policy → 403 if permission missing
  → service object (Compensations::*, PayrollRuns::*, Exports::*, …)
      Pundit.policy!(actor, record) again  defense in depth; also guards console/jobs
      transaction + AuditLogger.log
  → after_action verify_authorized / verify_policy_scoped
```

* **Centralized policies:** Pundit policies in `backend/app/policies/`.
  `ApplicationPolicy` denies every action and returns `scope.none` by default.
  A subclass has to grant each action explicitly.
* **No unchecked endpoints:** `verify_authorized` (on non-index actions) and
  `verify_policy_scoped` (on index) raise if an action never authorizes. A new
  endpoint can't skip authorization by accident.
* **IDOR:** member lookups always use `policy_scope(Model).find(id)`. An
  out-of-scope id gives **404**, the same as one that doesn't exist, so record
  existence doesn't leak. A record in scope but missing the action permission
  gives **403**.
* **Filters can't widen scope:** query filters (`department_id`,
  `country_code`, `q`) are applied *on top of* the policy scope.
* **Create and move checks:** `EmployeePolicy#create?` requires the new
  employee's department and country to be in scope. `Employees::Update`
  re-authorizes after assigning the new attributes, so a scoped user can't move
  an employee out of their scope.
* **Salary integrity:**
  * `update?` and `approve?` only allow `pending` salaries.
  * `approve?` forbids approving a salary you proposed yourself.
  * `Salaries::Update` rejects any attribute other than amount, currency and
    effective date (for example `status` or `approved_by_id`) with 403.
  * Approval takes a row lock and authorizes again.
* **Privilege escalation:**
  * `UserPolicy#assign_roles?` only lets a `users.manage` holder assign roles
    whose permissions they hold themselves. For example, HR Admin can't grant
    Super Admin.
  * Only `roles.manage` can edit role permissions.
  * Super Admin can't lose `roles.manage` or `users.manage`.
* **Field-level:** salary figures are only embedded in employee JSON and CSV
  exports when the viewer has `salaries.read`.
* **CSV export** is scoped like the list. Cells are escaped against formula
  injection.

## 6. Audit logging

`AuditLogger` writes an append-only `audit_logs` row (read-only once saved) and
a `[AUDIT]` line to the Rails log. Each row records the user, action, outcome
(`allowed` or `denied`), resource, metadata, IP address and request id.

| Logged | Where |
|---|---|
| Every 403 (policy denial) | `BaseController#forbidden` |
| Service-layer denials (logged once) | `ApplicationService#authorize!` |
| Salary create / update (before→after) / approve | `Salaries::*` |
| Employee create / update (changes) / delete, CSV export | services / `EmployeesController` |
| Logins (success and failure) | `SessionsController` |
| Role assignment, scope changes, role permission changes | `UsersController`, `RolesController` |
| Reference-data changes | departments / designations / salary structures controllers |

`amount` and `password` are in `filter_parameters`, so request logs never
contain salary figures or credentials.

## 7. Frontend

* `GET /api/v1/me` returns the user's roles, permission keys, scopes and the
  `org_wide` flag. `AuthProvider` loads it after login and on page reload, and
  exposes `can()` / `canAny()`. The session itself is an httpOnly cookie that
  JavaScript can't read; the frontend never stores a token.
* `navigation/navConfig.ts` lists each sidebar item with the permissions it
  needs. The sidebar and route guards both read from it.
* `RequirePermission` sends anonymous users to `/login` and users without the
  permission to `/403`.
* `<Can permission="…">` hides actions such as Add employee, Edit salary,
  Approve and Delete.
* The API client sends 401 responses to `/login` and 403 responses to `/403`.
* The **Access Denied** page shows the path that was denied and the permission
  it needs.

The frontend is **not** a security boundary. Every check it makes is
enforced again by the API.

## 8. Extending

* **New permission:** add it to `Matrix::PERMISSIONS` and to the relevant
  `ROLE_PERMISSIONS`, check it in a policy, add it to the `Permission` type in
  `frontend/src/types.ts`, and run `bin/rails db:seed`.
* **New role:** add it to `Matrix::ROLES` and `ROLE_PERMISSIONS`, then seed.
  Assign scopes to the role's users if it lacks `organization.access_all`.
* **New scope dimension (e.g. cost centre):** add a `scope_type`, extend
  `ScopeResolver#employees` and `#covers?`, and add specs to
  `scope_resolver_spec.rb`.
* **New endpoint:** inherit from `Api::V1::BaseController`. The `verify_*`
  callbacks make the endpoint fail until it calls `authorize` or
  `policy_scope`.

## 9. Tests

| Concern | Spec |
|---|---|
| Role-permission mappings | `backend/spec/lib/access_control/matrix_spec.rb` |
| Scope semantics | `backend/spec/lib/access_control/scope_resolver_spec.rb` |
| Policies per role | `backend/spec/policies/*` |
| Unauthorized employee access (IDOR, 401/403/404) | `backend/spec/requests/employee_access_spec.rb` |
| Department- and country-level restrictions (list, search, export, dashboard) | `backend/spec/requests/employee_access_spec.rb` |
| Super Admin organization-wide access | `backend/spec/requests/employee_access_spec.rb` |
| Unauthorized salary modification, Finance and Auditor read-only | `backend/spec/requests/salary_access_spec.rb` |
| Services enforcing authorization on their own | `backend/spec/services/salaries/service_authorization_spec.rb` |
| Privilege escalation, role edits | `backend/spec/requests/administration_spec.rb` |
| Sidebar, route guard / 403 page, hidden actions | `frontend/src/**/*.test.tsx` |
