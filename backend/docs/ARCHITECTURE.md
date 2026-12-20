# Backend Architecture (Rails API)

The backend's internals. System-wide decisions, the data model and the payroll design are in
[../../docs/ARCHITECTURE.md](../../docs/ARCHITECTURE.md). Access control is described in
[../../docs/ACCESS_CONTROL.md](../../docs/ACCESS_CONTROL.md). Work items: [TASKS.md](TASKS.md).

## Stack

Ruby 3.4 · Rails 8.1 (API only) · PostgreSQL (`db/structure.sql`, because of PL/pgSQL lock triggers) · Pundit ·
bcrypt · cookie sessions · Solid Queue (jobs, in the main database) · Active Storage on local disk · Active Record
Encryption (PAN, bank account) · caxlsx (Excel) · prawn + prawn-table (PDF) · roo (Excel import) · json_schemer
(rule-set validation) · RSpec + FactoryBot + shoulda-matchers + pundit-matchers + pdf-reader.

## Running

```bash
bin/setup                 # gems (into vendor/bundle), db:prepare (create, migrate, seed on first run)
bin/rails server          # http://localhost:3000. Use ../bin/dev to start the worker and SPA too.
bin/jobs                  # Solid Queue worker: payroll computation, exports, daily purge of expired files
bundle exec rspec         # tests
bin/ci                    # local quality gate: rspec, rubocop, bundler-audit, brakeman
```

Database settings come from `config/database.yml`. Locally it connects over the Postgres Unix socket as your OS
user. In Docker, `DB_HOST`, `DB_USERNAME` and `DB_PASSWORD` are set by `../docker-compose.yml`.

| Env var | Purpose | Default |
|---|---|---|
| `DB_HOST` / `DB_PORT` / `DB_USERNAME` / `DB_PASSWORD` | Database connection | Unix socket, OS user |
| `CORS_ORIGINS` | Allowed browser origins (comma separated) | `http://localhost:5173,http://127.0.0.1:5173` |
| `ALLOWED_HOSTS` | Extra `Host` headers accepted in development (Docker uses `backend`) | – |
| `RAILS_MAX_THREADS` | Puma threads / DB pool | 5 |

## Layers

```
HTTP ─▶ Api::V1::*Controller ─▶ Pundit policy (+ policy_scope) ─▶ Service ─▶ Model / Domain ─▶ PostgreSQL
              │                                                   │
              └─ serializers (JSON)                               └─ AuditLogger
Jobs ─▶ Service ─▶ Domain (pure) ─▶ insert_all (idempotent per run/employee)
```

| Directory | Responsibility | Rules |
|---|---|---|
| `app/controllers/api/v1/` | HTTP: parameters, status codes, serialization | Inherit `BaseController`; always `authorize` / `policy_scope`; look up records via `policy_scope(...).find`; no business logic |
| `app/policies/` | Who can do what, and on which records | `ApplicationPolicy` denies everything by default; check the permission **and** the scope |
| `app/services/` | Use cases (`Compensations::*`, `Employees::*`, `SalaryStructures::Save`, `StatutoryRuleSets::*`, `TaxDeclarations::Save`, `PayrollRuns::*`, `Exports::*`, `Imports::EmployeeImport`); `PayrollSettings` turns DB rows into engine inputs | Re-authorize the actor; run in a transaction; write an audit entry; raise `Pundit::NotAuthorizedError` on denial |
| `app/domain/payroll/` | Pure calculation: `Breakdown` (CTC → components), `Calculator` (one month: proration, LOP, segments, one-offs, arrears, trace), `TaxProjection` (TDS), `AnnualStatement`, `Statutory::{ProvidentFund,EmployeeStateInsurance,ProfessionalTax,IncomeTax}` | No ActiveRecord, no I/O; takes an immutable context and returns a result plus a trace |
| `app/lib/access_control/` | Permission matrix, seeder, scope resolver | The matrix is the single source of truth for roles and permissions |
| `app/serializers/` | JSON shape | Mask sensitive fields according to the viewer's permissions |
| `app/jobs/` | `ComputePayrollRunJob` → `ComputePayrollBatchJob` (250 employees each), `GenerateExportJob`, `PurgeExpiredExportsJob` (daily, `config/recurring.yml`) | Idempotent; retry-safe; progress stored in the database |

## Conventions

- **API:** `/api/v1`, JSON. Errors look like `{ error, details? }`. 401 means unauthenticated, 403 means permission
  missing, 404 means not found or out of scope, 422 means validation failed. Lists are paginated with
  `meta: { page, per_page, total }`.
- **Money:** `decimal(14,2)` / `BigDecimal`, serialized as **strings** (never floats). Currency is INR for payroll.
- **Dates:** ISO 8601. A payroll period is the first day of its month. A financial year is written `2026-27`.
- **Auditing:** every sensitive change and every denial goes through `AuditLogger`. Salary figures never appear in
  logs (`filter_parameters`).
- **New endpoint checklist:**
  1. Add a policy method.
  2. Add a scope if the endpoint lists records.
  3. Put mutations in a service.
  4. Write a request spec covering 401, 403 and 404 (out of scope).
  5. Add an audit entry.
  6. Add the route to the frontend's `src/api` types.
- **Reuse before you copy:** plain reference-data CRUD includes `Api::V1::ReferenceCrud`; paginated lists call
  `paginate` (`Api::V1::Pagination`); reference-data policies subclass `ReferenceDataPolicy`; a service that must
  re-check under a row lock uses `authorize_locked!`. Lists the frontend needs (such as Indian states) are served
  from `/reference/*` rather than copied.
- **Duplication review (Phase 7, 2026-12-20):** a scan for blocks of ≥ 8 lines that match once identifiers, strings
  and numbers are normalised went from 11 file groups to 5. What remains is idiom, kept on purpose: "find, authorize,
  call the service" in member actions, service `initialize` boilerplate, and the permission lists in
  `AccessControl::Matrix`.
- **New permission:** update `AccessControl::Matrix`, run `bin/rails db:seed`, update the matrix spec and
  `frontend/src/types.ts`.

## Sessions

`POST /session` sets an encrypted, httpOnly, `SameSite=Strict` cookie `sa_session` (secure in production). The
`sessions` table keeps only a SHA-256 digest of the token, so a database leak can't be replayed. Sessions last 12 h
and expire after 2 h idle. `DELETE /session` signs out this browser; `DELETE /session/all` revokes every session of
the user. Non-GET requests must carry `X-Requested-With: XMLHttpRequest` (with SameSite=Strict, this blocks CSRF).
Sign-in is rate-limited to 5 attempts a minute per IP (the 6th gets 429).

## Endpoints (`/api/v1`)

| Method & path | Permission |
|---|---|
| `POST /session`, `DELETE /session`, `DELETE /session/all`, `GET /me` | public / authenticated |
| `GET /reference/indian_states` | authenticated (public reference data, not audited) |
| `GET /dashboard` | `employees.read` (+ payroll totals, pending approvals, latest run by permission) |
| `GET/POST/PATCH/DELETE /employees`, `GET /employees/export` (CSV) | `employees.*` (scoped); PAN/bank unmasked with `employees.pii.read` |
| `GET /employees/:id/breakdown(.xlsx/.pdf)`, `GET /employees/:id/breakdown/preview` | `salaries.read` / `salaries.create` |
| `GET/POST /employees/:id/compensations`, `GET/PATCH/DELETE /compensations/:id`, `POST /compensations/:id/approve`, `GET /compensations/:id/breakdown(.xlsx/.pdf)` | `salaries.*` (scoped; approver ≠ proposer) |
| `GET /employees/:id/tax_declarations`, `PUT /employees/:id/tax_declarations/:fy` | `tax_declarations.read` / `.manage` |
| `/salary_components` | `salary_components.manage` (read also with `salaries.read`) |
| `/salary_structures`, `POST /salary_structures/preview` | `salary_structures.manage`; editing an in-use structure creates a new version |
| `/statutory_rule_sets`, `GET …/schema`, `POST …/:id/activate` | `statutory_settings.manage`; only drafts are editable |
| `GET/POST/DELETE /payroll_runs`, `POST …/:id/compute`, `POST …/:id/approve`, `GET …/:id/summary`, `POST …/:id/reconciliation` | `payroll.read` / `payroll.prepare` (org-wide) / `payroll.approve` (≠ preparer) |
| `GET /payroll_runs/:id/entries`, `GET /payroll_entries/:id`, `GET /payroll_entries/:id/payslip` | `payroll.read` (scoped; payslip only for approved runs) |
| `GET /payroll_runs/:id/inputs`, `PUT /payroll_runs/:id/inputs/:employee_id` | `payroll.read` / `payroll.inputs` (scoped; not on approved runs) |
| `GET/POST/DELETE /exports`, `GET /exports/:id/download` | owner only; kinds `payroll_register_xlsx`, `bulk_breakdown_xlsx`, `bulk_breakdown_pdf`; 410 after 7 days |
| `GET /imports/template`, `POST /imports` (`commit=true` to save) | `employees.create` + `salaries.create`, org-wide |
| `/departments`, `/designations` | read: `employees.read`; write: `*.manage` |
| `GET /audit_logs` (`page`, `per_page`, `outcome`, `action_name`) | `audit_logs.read` |
| `/users`, `PUT /users/:id/roles`, `PUT /users/:id/access_scopes`; `GET/PATCH /roles` | `users.manage`; `roles.manage` |
| `GET /up`, `GET /up/jobs` (queue latency) | public health checks |

## Payroll run lifecycle

```
draft ──compute──▶ computing ──▶ computed ──approve──▶ approved (DB triggers lock run, entries, lines, inputs)
                        └──────▶ failed ──compute──▶ …     ▲ inputs edited → needs_recompute (blocks approval)
```

- One run per month, created in order; the previous month must be approved first.
- `ComputePayrollRunJob` deletes old entries and enqueues batches. Each batch loads its context in bulk (compensations,
  inputs, declarations, YTD from approved runs in the same FY) and writes entries and line items with `insert_all!`.
  An error for one employee is stored on that entry; the run completes.
- Back-dated approved revisions produce arrears in the next run (each settled once).
- Approval needs `payroll.approve`, no entries in error, no pending recompute, and an approver who isn't the preparer.
- Benchmark: 10,008 employees computed in 15.2 s on one worker; register .xlsx in 5.0 s
  (`RAILS_ENV=test bin/rails perf:payroll N=10000`).

## Exports

Excel files escape formulas in user data (`Axlsx.escape_formulas = true`; intentional total formulas opt out) and
use an INR number format with Indian digit grouping. PDFs use the built-in Helvetica font, so amounts are labelled
"INR" (it has no ₹ glyph). Generated files live in Active Storage (`storage/`) for 7 days.

## Testing strategy

Two suites, run separately by `bin/ci`:

- **Unit suite** (`spec/` except `spec/requests`): one class per spec, no HTTP stack. It alone must reach **100% line
  and ≥ 90% branch coverage** of `app/` (SimpleCov, enforced; `app/mailers/application_mailer.rb` is excluded as
  unused Rails boilerplate).
- **Integration suite** (`spec/requests`): end-to-end HTTP checks on top: 401/403/404/422, scope filtering on lists
  and exports, cookies and audit rows. It does not count toward the coverage gate.

Unit specs are **pure by layer**. In a pure layer an example fails if it runs a single SQL query (`:pure` metadata,
set from the directory by `spec/support/pure.rb`); records are `build_stubbed` or `instance_double`s.

| Layer | Spec dir | Database | Collaborators |
|---|---|---|---|
| Domain (payroll engine) | `spec/domain` | none (pure) | plain Ruby values |
| Access-control matrix | `spec/lib/access_control/matrix_spec.rb` | none (pure) | constants |
| Policies and policy scopes | `spec/policies` | none (pure) | stubbed `User#permission?`, `ScopeResolver` |
| Serializers | `spec/serializers` | none (pure) | `build_stubbed` records |
| Controllers | `spec/controllers` | none (pure) | authentication, `authorize`, `policy_scope` and services stubbed; params, status and JSON checked |
| Jobs | `spec/jobs` | none (pure) | services and records stubbed; idempotency and progress checked |
| Models | `spec/models` | test DB | validations, callbacks, scopes, constraints |
| Services | `spec/services` | test DB | other services, jobs and `AuditLogger` stubbed where they are not the subject; transactions and re-authorization checked |
| Scope resolver, seeder | `spec/lib/access_control` | test DB | – |
| Requests (integration) | `spec/requests` | test DB | none stubbed |

