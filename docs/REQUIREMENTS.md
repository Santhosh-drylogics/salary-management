# Requirements

This document records what was asked for, the questions asked about it and the answers given, and what is in and
out of scope. Design: [ARCHITECTURE.md](ARCHITECTURE.md) (as built) and
[PLATFORM_ARCHITECTURE.md](PLATFORM_ARCHITECTURE.md) (the complete product). How the work was done with AI tools:
[AI_WORKFLOW.md](AI_WORKFLOW.md).

## 1. The problem

The company calculates and manages salaries in Excel. The goal is a salary-management application that automates
this, and in the end can **export each employee's salary breakdown as Excel and PDF**. Access to salary data must be
controlled strictly: who may see or change it depends on a user's roles and on which part of the organisation they
are responsible for.

The requirements arrived in two steps: first an access-control brief (§2), then the payroll problem itself (§3).

## 2. Original brief: access control (verbatim)

> **Role-Based, Designation-Based and Scope-Based Access Control**
>
> Implement a configurable access-control architecture.
>
> IMPORTANT: Keep user roles, employee designations, and organizational access scopes as separate concepts.
>
> **Roles and Permissions.** Create: roles, permissions, user_roles, role_permissions. Support multiple roles per
> user. Create granular permissions such as: employees.read, employees.create, employees.update, employees.delete,
> salaries.read, salaries.create, salaries.update, salaries.approve, departments.manage, designations.manage,
> salary_structures.manage, audit_logs.read, users.manage, roles.manage.
>
> **Initial Roles.** Seed the following roles: Super Admin, HR Admin, HR Manager, HR Executive, Finance Manager,
> Department Head, Auditor. Create role-permission mappings using the permission matrix documented in the
> architecture.
>
> **Designation Management.** Create a Designation model associated with Department. Fields: name, department_id,
> level, description, active. Employees must be associated with designations independently of user roles.
>
> **Organizational Access Scopes.** Support access restrictions by: Department, Country. Users should only access
> employees and salary records within their authorized scope unless they have an explicit organization-wide
> permission.
>
> **Backend Enforcement.**
> - Enforce authorization in Rails API controllers and service layers.
> - Never rely solely on frontend route protection.
> - Use a centralized authorization mechanism such as Pundit or an equivalent policy framework.
> - Validate access to individual employee records to prevent IDOR vulnerabilities.
> - Apply scope filtering to list, search, dashboard and export endpoints.
> - Default to deny when permission is missing.
> - Prevent unauthorized salary updates.
> - Log sensitive authorization and salary operations.
>
> **Frontend Enforcement.**
> - Dynamically render sidebar navigation based on permissions.
> - Hide unauthorized actions.
> - Protect frontend routes.
> - Display a meaningful 403 Access Denied page.
> - Retrieve user roles and permissions through the authenticated current-user API.
>
> **Testing.** Add tests for: role-permission mappings; unauthorized employee access; unauthorized salary
> modification; department-level restrictions; country-level restrictions; Finance read-only access; Auditor
> read-only access; Super Admin organization-wide access.
>
> Document the access-control architecture in docs/ARCHITECTURE.md.

**Where each part is met:** [ACCESS_CONTROL.md](ACCESS_CONTROL.md) describes the design; the role-permission matrix
lives in `backend/app/lib/access_control/matrix.rb`; each listed test area has request specs under
`backend/spec/requests/` and policy specs under `backend/spec/policies/`.

## 3. The payroll problem (the follow-up request)

> "Lets start from planning. In the planning phase lets create overall system architecture, plans and tasks. Ask
> questions on system architecture and clarify what we need. Finally I need to export the salary breakdown of
> employees as excel/pdf format. Right now they are processing and managing in excel. So salary management should
> be automated."

## 4. Clarifying questions and answers

Questions were asked before any design or code. Where an answer was given, it became a decision (numbered D1–D12
in [ARCHITECTURE.md](ARCHITECTURE.md) §1).

| Topic | Question | Answer |
|---|---|---|
| Stack | Frontend stack? | React + Vite + TypeScript |
| Stack | Database and test framework? | PostgreSQL + RSpec |
| Stack | Authentication? | JWT at first; replaced by **httpOnly cookie sessions** when login was hardened in Phase 1 |
| Calculation | How is a salary breakdown calculated? | **India statutory engine** (PF, ESI, Professional Tax, income tax) |
| Scope | What does "automating salary management" cover? | **Compensation management + monthly payroll** |
| Data | How does the Excel data get in? | **One-time migration** only, using the app's own .xlsx template (no sample of HR's workbook was available) |
| Exports | Which exports? | **Payroll register (Excel)** and **salary breakdown per employee (Excel and PDF)** |
| Countries | Which countries get payroll? | **India only, extensible**; US employees stay as HR records |
| Tax | How complete is income tax (TDS)? | **Old and new regimes, with declarations** |
| Approval | Who approves a payroll run? | **Single approval by the Finance Manager**, who can't be the preparer |
| Run scope | How do runs relate to access scopes? | **One organisation-wide run per month; scoped users see only their employees** |
| Jobs | How is long-running work handled? | **Solid Queue** (Postgres-backed background jobs) |
| Self-service | Do employees log in? | **No: HR enters data on their behalf** |
| Tenancy | One company or several? | **Single company** |
| Scale | How many employees? | **5,000+**, which set the batching, indexing and export design |
| Statutory values | No Finance sign-off on PF/ESI/PT/tax values yet | **Seed standard defaults**, marked unverified ([statutory/FY2026-27.md](statutory/FY2026-27.md)) |
| Design | How should the UI look? | A **Minimals-style look on our own MUI theme** (no paid template) |
| Tests | What does "pure unit test" mean? | **By layer**: no database for domain, policies, serializers, controllers and jobs; a test database for models and services |
| Tests | Coverage target? | Unit suite alone at **100% lines and at least 90% branches** (reached 100% of both) |

## 5. Non-functional requirements

| Area | Requirement | Met by |
|---|---|---|
| Security | Default deny; authorization re-checked in services; no IDOR; salary data never in logs | Pundit policies and scopes, service-level checks, 404 for out-of-scope records, `filter_parameters` |
| Privacy | PAN and bank account numbers protected | Active Record Encryption; masked unless the user holds `employees.pii.read` |
| Auditability | Sensitive actions and denials recorded; approved payroll can be explained later | Audit log; each payroll entry stores a snapshot and a calculation trace |
| Integrity | Approved payroll can't change; money never uses floats | Database trigger locks approved runs; `decimal(14,2)` and `BigDecimal`, sent as strings |
| Scale | 5,000+ employees | Batched, idempotent computation; the benchmark computes 10,008 employees in 15.2 s ([TRADEOFFS_AND_PERFORMANCE.md](TRADEOFFS_AND_PERFORMANCE.md)) |
| Quality | Fast, deterministic, readable tests; a single quality gate | `bin/check`: coverage gate, request specs, RuboCop, bundler-audit, Brakeman, oxlint, tsc, Vitest, build |
| Running | A local application | `bin/dev` or Docker Compose; backups with `bin/backup` / `bin/restore` |

## 6. Out of scope, and why

These were left out **because of the time available for this build**. The time went into making the payroll core
correct, secure and tested, since every other module depends on it. Each item is placed in the target architecture
in [PLATFORM_ARCHITECTURE.md](PLATFORM_ARCHITECTURE.md) §3.

- Employer onboarding, several companies (tenants), subscriptions
- Employee self-service, and employees entering their own data
- Leave and attendance (loss-of-pay days are entered by HR)
- Payroll outside India, currencies and exchange rates
- Published payslips with an archive, Form 16, tax returns, proof verification
- Email and in-app notifications
- Salary payments, bank integrations and payment reconciliation

## 7. Still open before real use

These need people outside the build team; the software treats each as configuration.

1. Finance or a payroll consultant must verify the FY 2026-27 statutory values.
2. A sample of HR's real workbook is needed for golden test cases.
3. A parallel run of one to two months against Excel, with zero unexplained differences, before go-live.
