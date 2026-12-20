# Frontend Tasks

Frontend work items. Backend counterparts are in [../../backend/docs/TASKS.md](../../backend/docs/TASKS.md). The
cross-app overview is in [../../docs/TASKS.md](../../docs/TASKS.md).

Sizes: **S** ≤ ½ day, **M** 1–2 days, **L** 3–5 days. **Done** means: tests written, `pnpm check` green, and docs
updated. Status: ☐ todo · ◐ in progress · ☑ done

## Phase 0: Access control (done)

☑ Login and `/me` auth context · ☑ permission-driven sidebar · ☑ route guards · ☑ `<Can>` action hiding ·
☑ 403 page · ☑ employees, salary approval, admin pages · ☑ 12 tests

## Status (2026-12-19)

Phases 1–4 are built and Phase 5 is partly done: **61 tests in 18 files**; `pnpm check` (oxlint, tsc, vitest, build) is green.
The pages were checked in the browser against the seeded data: sign in and out, dashboard, payroll run, register export,
Finance approval and lock, breakdown with Excel and PDF downloads, structure editor preview, and statutory rules.

## Phase 1: Foundations

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ FE-1.0 | **Design system: Minimals-style MUI theme.** Own MUI theme matching the Minimals look (Public Sans, primary `#00A76F`, grey scale `#F4F6F8`…`#1C252E`, 16px cards with soft shadows, 8px controls), dashboard layout (light grouped sidebar, blurred top bar, account menu), re-skin of every existing page and of the 403/404/login pages. No Minimals template code is copied | L | – | Every page uses theme tokens (no `index.css` hand-styling left); all tests pass; screenshots reviewed |
| ☑ FE-1.1 | Local quality gate: `pnpm check` (oxlint, tsc, vitest, build); fix the existing lint warnings (split `ui.tsx` helpers from components); route-level code splitting | S | – | `pnpm check` exits 0 with no warnings |
| ☑ FE-1.2 | Server-paginated tables with MUI X DataGrid (MIT) in `paginationMode="server"`, plus sorting and filters; adopt on Employees and Audit log | M | FE-1.0 | Handles 5,000+ rows via the API; keyboard accessible; tests **Done:** Employees (sort, department/country filters) and Audit log; payroll entries and inputs are server-paginated too. |
| ☑ FE-1.3 | Money and number formatting (`en-IN`, ₹, lakh grouping), date and FY helpers, form field components with error display | S | – | Unit tests for formatting edge cases |
| ☑ FE-1.4 | Async job UX: `useJobPolling`, progress bar, download helper for `export_files` | S | BE-1.3 | Shows a 410 for an expired download clearly |
| ☑ FE-1.5 | Auth to match BE-1.6 (cookie session or refresh flow), logout calls the API, session-expired notice | M | BE-1.6 | No token left in `localStorage` (if cookies chosen); tests **Done:** httpOnly cookie session; `X-Requested-With` on every request; "Sign out" and "Sign out on all devices"; session-ended notice on the login page; a test asserts nothing is in `localStorage`. |
| ☑ FE-1.6 | Permission v2: `Permission` type, `navConfig`, fixtures; employee **Statutory** tab (PAN, UAN, ESI, state, bank) with masked display | M | BE-1.4, BE-1.5, BE-1.7 | Finance/Auditor fixtures match the v2 matrix; masked values shown to HR Executive |

## Phase 2: Compensation & salary breakdown

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ FE-2.1 | Salary components page (CRUD, kind and flag toggles) | M | BE-2.1 | Hidden without `salary_components.manage` |
| ☑ FE-2.2 | Structure editor: ordered component rules, calc-type inputs, validation messages from the API, **live breakdown preview** for a sample CTC | L | BE-2.2, BE-2.5 | Preview updates as you type (debounced); shows the API's 422 explanation |
| ☑ FE-2.3 | Employee **Compensation** tab: CTC history, propose a revision with a preview, approve (hidden for self-proposed) | M | BE-2.4, BE-2.5 | Matches Phase 0 salary approval behaviour |
| ☑ FE-2.4 | **Salary breakdown view** (earnings / deductions / employer contributions × monthly / annual) with **Download Excel** and **Download PDF** buttons | M | BE-2.6, BE-2.7 | Files download with sensible names; errors shown |
| ☑ FE-2.5 | Bulk breakdown export from the Employees list (current filters → async job) | S | BE-2.8, FE-1.4 | Progress, then download |

## Phase 3: India statutory

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ FE-3.1 | Statutory settings: FY rule-set list, structured editor per section (PF, ESI, PT by state, tax regimes), diff against active, activate | L | BE-3.1 | Validation errors mapped to fields; activation needs confirmation |
| ☑ FE-3.2 | Employee **Tax declarations** tab: FY selector, regime, category amounts (from rule set), rent and metro | M | BE-3.8 | Read-only for `tax_declarations.read` |
| ☑ FE-3.3 | Breakdown view shows PF, ESI, PT, estimated TDS (with expandable working) and net pay | M | BE-3.10 | TDS working matches the API trace |

## Phase 4: Monthly payroll runs

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☑ FE-4.1 | Payroll runs list + create run for a period | S | BE-4.2 | Create hidden without `payroll.prepare` |
| ☑ FE-4.2 | Inputs grid: LOP days and one-off items per employee (paginated, inline edit, bulk save) | L | BE-4.3, FE-1.2 | Scoped users see only their employees; locked runs read-only |
| ☑ FE-4.3 | Run detail: compute button, live progress, totals, department/country summary, variance flags, entries table, entry drill-down with calculation trace | L | BE-4.4, BE-4.7 | Entries in error highlighted; recompute prompt after input changes |
| ☑ FE-4.4 | Approve and lock flow: confirmation showing totals; hidden for the preparer; locked badge | S | BE-4.2 | Finance fixture sees Approve; HR Admin (preparer) doesn't |
| ☑ FE-4.5 | Exports centre page: my exports, status, download, expiry | S | BE-1.3, FE-1.4 | – |
| ☑ FE-4.6 | **Payroll register** download from the run detail (async) | S | BE-4.8, FE-1.4 | – |

## Phase 5: Go-live

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ◐ FE-5.1 | Accessibility and usability pass (keyboard, focus, contrast, empty and loading states) | M | Phase 4 | No critical issues in an audit **Partly:** labelled controls, keyboard-operable upload and menus, empty and loading states, an error boundary per page. A formal audit is still to do. |
| ◐ FE-5.2 | In-app help text for HR and Finance; user-guide screenshots | S | Phase 4 | Reviewed by HR **Partly:** page subtitles, inline hints (maker-checker, recompute, unverified statutory values, masking). User-guide screenshots still to do. |

## Phase 7: DRY refactor

Same goal and rule as the backend's Phase 7 ([../../backend/docs/TASKS.md](../../backend/docs/TASKS.md)): less
repeated code, **no visible change**. `pnpm check` (tests, lint, types, build) must stay green after each task.

| ID | Task | Size | Depends | Acceptance |
|---|---|---|---|---|
| ☐ FE-7.1 | `useServerPagination(pageSize)` hook in `src/hooks`: the DataGrid `paginationModel`, `page`/`per_page` query params and `resetPage()` for filter changes. Used by the Employees, Audit log and payroll Entries tables. | S | – | Hook tests (reset on filter change, 1-based `page` sent to the API); the three tables behave as before |
| ☐ FE-7.2 | `StateSelect` component (Indian work-state dropdown with optional "Not set"), used by Add employee and the Statutory tab, and anywhere else the list is rendered as a select. | S | FE-7.3 | One definition of the dropdown; existing form tests pass |
| ☐ FE-7.3 | Load the state list from `GET /reference/indian_states` (BE-7.5) once per session through a small cached hook; remove `INDIAN_STATES` from `types.ts`. The 4 places that show or pick a state use it. | S | BE-7.5 | No hard-coded state list left in `src/`; while the list loads, the state code is shown in place of its name |
| ☐ FE-7.4 | Re-run the duplication scan on `src/` and record the result in ARCHITECTURE.md | S | FE-7.1 – 7.3 | No repeated block of ≥ 10 normalised lines outside routes and types |

