# Backend Tasks

Backend work items. Frontend counterparts are in [../../frontend/docs/TASKS.md](../../frontend/docs/TASKS.md). The
cross-app overview, phases and blockers are in [../../docs/TASKS.md](../../docs/TASKS.md).

Sizes: **S** ≤ ½ day, **M** 1–2 days, **L** 3–5 days. **Done** means: specs written, `bin/ci` green, and this file
plus the docs updated. ⛔ = blocked on an open question (root `docs/ARCHITECTURE.md` §12).
Status: ☐ todo · ◐ in progress · ☑ done

## Phase 0: Access control (done)

☑ RBAC tables, matrix and seeder · ☑ designations · ☑ department/country scopes · ☑ Pundit policies with default
deny · ☑ IDOR-safe lookups · ☑ services re-authorize · ☑ audit log · ☑ sessions and `/me` (JWT, replaced by cookie sessions in BE-1.6) · ☑ Docker image ·
☑ 114 specs

## Status (2026-12-20)

Phases 1–6 are built. `bin/ci` passes: **1,055 unit examples at 100% line and 100% branch coverage** (gate: 100% / 90%),
**91 request specs**, RuboCop, bundler-audit, Brakeman 0 warnings.
Still open: Finance sign-off of the FY 2026-27 statutory values (Q8 / BE-3.12), and golden cases from HR's workbook
(Q1 / BE-3.11). Defaults chosen for Q2–Q7 are listed in
[docs/statutory/FY2026-27.md](../../docs/statutory/FY2026-27.md).

## Phase 1: Foundations

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-1.1 | Local quality gate: `bin/ci` runs rspec, rubocop, bundler-audit, brakeman (no remote CI) | S | – | `bin/ci` exits 0; a failing spec makes it exit non-zero |
| ☑ BE-1.2 | Solid Queue: install, `bin/jobs`, `worker` process in `../bin/dev` and Compose, queue-latency health endpoint | S | – | A sample job enqueued from the console runs in the worker; `/up/jobs` reports latency |
| ☑ BE-1.3 | Active Storage (local disk) + `export_files` (kind, params, status, row_count, expires_at, requested_by), signed expiring download endpoint, purge job | M | BE-1.2 | Another user's file → 404; an expired file → 410; downloads audited |
| ☑ BE-1.4 | Employee master fields: `date_of_joining`, `date_of_leaving`, `pan`, `uan`, `esi_number`, `work_state`, `bank_account_number`, `ifsc`, `pf_opted_out`, `tax_regime`; format validations | M | – | Invalid PAN/IFSC/state → 422 with field errors; seeds updated |
| ☑ BE-1.5 | Active Record Encryption for PAN (deterministic) and bank account; serializer masking unless `payroll.approve` or HR Admin; `filter_parameters` | M | BE-1.4 | The database column holds ciphertext; HR Executive sees `ABCDE****F`; the full value only for permitted roles **Done as:** masking is driven by the new `employees.pii.read` permission (HR Admin, Finance Manager, Super Admin). |
| ☑ BE-1.6 | Auth hardening: httpOnly SameSite cookie session (or short-lived JWT + refresh), server-side revocation, logout, login rate limit (Rails 8 `rate_limit`) | M | – | Logout invalidates the session; 6th failed login within a minute → 429 **Done as:** encrypted httpOnly `sa_session` cookie (SameSite=Strict), only a SHA-256 digest stored in `sessions`; 12 h TTL, 2 h idle; `DELETE /session` and `DELETE /session/all`; `X-Requested-With` required on writes; JWT removed. |
| ☑ BE-1.7 | Permission matrix v2: `salary_components.manage`, `statutory_settings.manage`, `tax_declarations.read/manage`, `payroll.read/inputs/prepare/approve`; Finance Manager org-wide + `payroll.approve`; update specs | M | – | `matrix_spec` matches root ARCHITECTURE §6; country-scope specs use HR Manager |

## Phase 2: Compensation & salary breakdown

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-2.1 | `salary_components` model + CRUD API + India seed set (Basic, HRA, Special Allowance, LTA, Employer PF, Gratuity, …) | M | BE-1.7 | Code is unique; kind and flags validated; a component used in a structure can't be deleted |
| ☑ BE-2.2 | Structures v2: `structure_components` (percent_of_ctc, percent_of_component, fixed, balancing, statutory), versioning, validation (exactly one balancing component, no cycles) | L | BE-2.1 | Editing an in-use structure creates version N+1; an invalid structure → 422 explaining why |
| ☑ BE-2.3 | `Payroll::Breakdown` (pure): CTC → annual/monthly components, rounding, employer contributions inside CTC | M | BE-2.2 | Property test (1,000 random CTCs): components add up to exactly CTC, none negative |
| ☑ BE-2.4 | `compensations` replacing `salaries`: migration of existing rows, propose/approve services (maker-checker), policies, audit | L | BE-2.2 | Old salary data preserved as compensations; all Phase 0 salary specs ported and passing |
| ☑ BE-2.5 | `GET /employees/:id/breakdown?ctc=&structure_id=` preview + `GET /compensations/:id/breakdown` | S | BE-2.3, BE-2.4 | Out-of-scope employee → 404; preview needs `salaries.create` |
| ☑ BE-2.6 | **Breakdown .xlsx** (`caxlsx`): employee header; earnings / deductions / employer contributions; monthly and annual columns; totals as formulas; number formats | M | BE-2.3, BE-1.3 | Read back with `roo`: values numeric, totals correct, no formula injection |
| ☑ BE-2.7 | **Breakdown .pdf** (`prawn`, `prawn-table`): same content, header, footer with generator and time | M | BE-2.6 | `pdf-reader` text contains every component and the totals |
| ☑ BE-2.8 | Bulk breakdown export (filtered + scoped) as an async job → .xlsx (one sheet per employee) or zip of PDFs | M | BE-2.6, BE-2.7, BE-1.2 | Scoped user gets only their own employees; progress and status in `export_files` |

## Phase 3: India statutory engine

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-3.1 | `statutory_rule_sets`: JSON schema, FY versioning, draft → active → retired, `statutory_settings.manage`, audit with diff | M | BE-1.7 | An invalid params document → 422 naming the path; only one active set per FY |
| ☑ BE-3.2 | `Payroll::Context`, `Result`, calculation trace; engine skeleton running the breakdown | M | BE-2.3 | Spec proves no ActiveRecord access inside `app/domain` |
| ☑ BE-3.3 | Proration: paid-days basis (calendar / 30 / working), LOP, joining/leaving, mid-month revision segments | M | BE-3.2 | Table-driven specs for each basis and edge case |
| ☑ BE-3.4 | Provident Fund: employee/employer, wage ceiling option, EPS/EPF split, opt-out | M | BE-3.2 ⛔Q2 | Golden cases match |
| ☑ BE-3.5 | ESI: threshold, contribution-period lock, rates | M | BE-3.2 ⛔Q3 | Crossing the threshold mid-period keeps ESI until the period ends |
| ☑ BE-3.6 | Professional Tax: state slab tables, special months | M | BE-3.2 ⛔Q4 | Specs per configured state |
| ☑ BE-3.7 | Income tax: old/new regime slabs, standard deduction, rebate, surcharge with marginal relief, cess | L | BE-3.1 | Worked examples signed off by Finance match |
| ☑ BE-3.8 | `tax_declarations` model + API (HR enters; regime; categories from the rule set; rent and metro for HRA) | M | BE-3.1 | Needs `tax_declarations.manage` + scope; audited |
| ☑ BE-3.9 | TDS projection: YTD + current + projected months; old-regime exemptions; monthly TDS ≥ 0 | L | BE-3.7, BE-3.8 | Year-end total deducted = annual tax ± ₹1 for a mid-year joiner with a revision |
| ☑ BE-3.10 | Breakdown API and exports include statutory deductions, employer contributions, estimated TDS, net pay | M | BE-3.4–3.9, BE-2.6 | Exports updated; specs updated |
| ◐ BE-3.11 | Golden test suite from HR's Excel (anonymised fixtures in `spec/fixtures/golden/`) | M | ⛔Q1 | Every golden case matches to the rupee **Partly:** hand-checked cases (₹12L CTC; ESI employee; mid-month joiner; LOP; old-regime HRA + 80C) and a ±₹1 year-end TDS property spec are in `spec/domain/payroll`. HR golden cases still need the sample workbook (Q1). |
| ◐ BE-3.12 | Seed the FY 2026-27 rule set and record Finance sign-off | S | BE-3.1 | Checklist completed in `docs/statutory/FY2026-27.md` **Seeded** from `config/statutory/india_fy2026_27.json` with `unverified: true`; the UI and every export show a warning until Finance signs off ([docs/statutory/FY2026-27.md](../../docs/statutory/FY2026-27.md)). |

## Phase 4: Monthly payroll runs

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-4.1 | Schema: `payroll_runs`, `payroll_inputs`, `payroll_entries`, `payroll_line_items`; unique (run, employee); DB trigger blocks changes after approval | M | BE-3.2 | Raw SQL update on an approved run's entry raises |
| ☑ BE-4.2 | Run lifecycle services and policies: create/compute (`payroll.prepare`, org-wide), approve and lock (`payroll.approve`, approver ≠ preparer, no entries in error) | M | BE-4.1, BE-1.7 | Self-approval → 403; entries in error → 422; audit for every transition |
| ☑ BE-4.3 | Inputs API: LOP and one-off items per employee; scoped; marks the run "needs recompute" | M | BE-4.1 | Out-of-scope employee → 404; edits to a locked run → 403 |
| ☑ BE-4.4 | `ComputePayrollRunJob` + batch jobs (~250 employees per batch): bulk loading, idempotent upsert, progress, per-entry errors | L | BE-4.1, BE-3.10, BE-1.2 | Recompute gives identical results; one bad employee doesn't fail the run |
| ☑ BE-4.5 | YTD aggregation from locked runs (indexed) feeding TDS | M | BE-4.4 | Query plan uses the index; specs across an FY boundary |
| ☑ BE-4.6 | Arrears: back-dated revisions and corrections after lock become difference line items in the next run | L | BE-4.4 | Back-dated hike for 2 locked months → arrears = 2 × monthly difference |
| ☑ BE-4.7 | Run summary API: totals, department/country breakdown, variance against the previous run | M | BE-4.4 | Variances above the threshold flagged per employee |
| ☑ BE-4.8 | **Payroll register .xlsx**: dynamic component columns, department subtotals, summary sheet, statutory totals sheet, scoped, streaming above 20k rows | L | BE-4.4, BE-1.3 | Grand total net = `SUM(net_pay)`; scoped user sees only their own rows |
| ☑ BE-4.9 | Benchmark: 10k synthetic employees (`bin/rails perf:payroll`) | M | BE-4.4, BE-4.8 | Compute < 5 min on 2 workers; register < 60 s; no N+1 (Bullet / query-count spec) **Result:** 10,008 employees computed in 15.2 s on one worker process (922 queries ≈ 0.09/employee, 0 errors); register .xlsx in 5.0 s. Run with `RAILS_ENV=test bin/rails perf:payroll N=10000`. |

## Phase 5: Migration & go-live

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-5.1 | Column mapping for HR's workbook (`config/import/legacy_mapping.yml`) | S | ⛔Q1 | Mapping reviewed with HR **Replaced** (decision with user): we import our own `.xlsx` template (`GET /imports/template`) instead of mapping HR's workbook. |
| ☑ BE-5.2 | `bin/rails import:legacy[file.xlsx]` with `DRY_RUN=1` / `COMMIT=1`; error report .xlsx; single transaction; audit per row | M | BE-5.1, BE-2.4, BE-1.4 | A dry run changes nothing; one bad row in commit mode rolls everything back **Done as:** `POST /imports` (UI) and `bin/rails import:legacy[file.xlsx]` (`COMMIT=1 ACTOR=email`); dry run by default. |
| ☑ BE-5.3 | Reconciliation report .xlsx: system vs Excel per employee per component | M | BE-4.8, BE-5.2 | Differences highlighted; summary per component |
| ☑ BE-5.4 | Security review of new endpoints (authz, IDOR on runs/entries/exports, masking), `bin/bundler-audit`, Brakeman | M | Phase 4 | Findings fixed or documented |
| ☑ BE-5.5 | Local operations: `bin/backup` (pg_dump + storage), `bin/restore`, restore drill, log rotation | M | BE-1.3 | Restore onto an empty database reproduces a locked run's register byte-for-byte **Drill passed 2026-12-19:** backup → `DB_NAME=sa_restore_drill SKIP_STORAGE=1 bin/restore` → approved entries hash identical; lock triggers active in the restored DB. Log rotation: Rails' default `log/` files; rotate with logrotate if kept running long-term. |

## Phase 6: Unit-test coverage

Decisions (2026-12-20, with user): pure unit tests **mixed by layer** (no DB for domain, policies, serializers,
controllers, jobs; test DB for models and services); the **unit suite alone** is measured; gate **100% lines,
≥ 90% branches**; controllers get stubbed **controller specs**. Starting point: unit suite alone covers 27.0% of lines
(whole suite 89.8%). See [ARCHITECTURE.md § Testing strategy](ARCHITECTURE.md#testing-strategy).

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-6.1 | Coverage tooling: SimpleCov (lines + branches) behind `COVERAGE=1`; `bin/ci` runs the unit suite with the gate, then `spec/requests` separately; `:pure` metadata that fails on any SQL, set by directory | S | – | Dropping one covered line below 100% fails `bin/ci`; a pure spec that queries fails |
| ☑ BE-6.2 | Controller specs for all `Api::V1` controllers and `HealthController` (stubbed auth, policies, services) | L | BE-6.1 | Every action: success, 422 and not-found paths; `app/controllers` 100% lines |
| ☑ BE-6.3 | Service specs: payroll runs, exports, breakdowns | L | BE-6.1 | `app/services/{payroll_runs,exports,breakdowns}` 100% lines |
| ☑ BE-6.4 | Service specs: compensations, employees, imports, structures, statutory rule sets, tax declarations, audit logger, dashboard, settings | L | BE-6.1 | Remaining `app/services` 100% lines |
| ☑ BE-6.5 | Pure policy specs (rewrite the DB-backed ones), serializer specs, job specs | M | BE-6.1 | `app/policies`, `app/serializers`, `app/jobs` 100% lines with zero SQL |
| ☑ BE-6.6 | Model and domain gaps | M | BE-6.1 | `app/models`, `app/domain` 100% lines |
| ☑ BE-6.7 | Gate on: 100% lines / ≥ 90% branches; docs and counts updated | S | BE-6.2–6.6 | `bin/ci` green with the gate enforced |

**Phase 6 result:** unit suite alone 27.0% → **100% lines, 100% branches**; pure layers run zero SQL. Bugs found by the
new specs and fixed (each with a regression spec): 500 instead of 400 for an unknown export kind or malformed financial
year; duplicate access scopes allowed (NULLs distinct in the unique index); run summary crash on a previous net pay of
0; bulk breakdowns in id order instead of employee code; professional-tax deduction shown as 2499.999…; unreadable
export-job refusal message; double space in an import error. Noted, not changed: `PUT /users/:id/access_scopes` with an
empty list is a 400, so a user's last scope can't be removed through it.

## Phase 7: DRY refactor

Goal: remove the copy-paste the 2026-12-20 duplication review found, **with no change in behaviour**. Every API
response, status code, audit entry and permission check stays the same; the Phase 6 suites (unit at 100% lines and
branches, plus request specs) are the safety net and must stay green after each task. One commit per task.

Review method: a scan for blocks of ≥ 8 lines that match once identifiers, strings and numbers are normalised,
then each hit checked by hand. No exact copies were found in `app/`.

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ BE-7.1 | `Api::V1::ReferenceCrud` concern for the plain reference-data controllers (departments, designations, salary components): index/show/create/update/destroy, audit `<model>.<action>` entries, `destroy` refusal as 422. Each controller declares only its model, permitted params and any extra actions. | M | – | The three controllers shrink to their differences (~150 → ~60 lines in all); their controller and request specs pass unchanged |
| ☐ BE-7.2 | `ReferenceDataPolicy` base: `index?` = `employees.read` or the manage permission, writes = the manage permission. `DepartmentPolicy` and `DesignationPolicy` become two-line subclasses naming their permission. | S | – | Policy specs pass unchanged; the permission matrix is untouched |
| ☐ BE-7.3 | `Api::V1::Pagination` concern: `paginate(relation, default_per_page:)` reads and clamps `page`/`per_page` and returns the page plus `meta: { page, per_page, total }`; one `MAX_PER_PAGE` (100) in place of four. Used by employees, audit logs, payroll entries and payroll inputs. | S | – | Same `meta` shape and clamping (specs for `per_page=0`, `per_page=500`, `page=0`) |
| ☐ BE-7.4 | `ApplicationService#authorize_locked!(actor, record, query, action:)`: check, `lock!` inside the caller's transaction, check again. Used by compensation approve, payroll-run approve and payroll-run compute. | S | – | The "refused under the row lock" specs pass unchanged |
| ☐ BE-7.5 | `GET /api/v1/reference/indian_states` (any signed-in user; public data, no audit), served from `India::STATES`, so the frontend can drop its copy (FE-7.3). | S | – | Request and controller specs; returns code → name in the backend's order |

**Not changed, on purpose:** services keep their own `initialize`/`call` shape (similar, not duplicated); the
`App.tsx` route list and the type definitions are declarations, not logic.

