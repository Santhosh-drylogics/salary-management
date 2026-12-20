# System Architecture: Salary Assessment & India Payroll

Status: **Proposed** (planning phase, 2026-12-19). Plan: [ROADMAP.md](ROADMAP.md). Work items: [TASKS.md](TASKS.md)
(overview) → [backend](../backend/docs/TASKS.md) / [frontend](../frontend/docs/TASKS.md). App internals:
[backend/docs/ARCHITECTURE.md](../backend/docs/ARCHITECTURE.md), [frontend/docs/ARCHITECTURE.md](../frontend/docs/ARCHITECTURE.md).
Access-control details: [ACCESS_CONTROL.md](ACCESS_CONTROL.md). The whole product, beyond what is built, is drawn in
[PLATFORM_ARCHITECTURE.md](PLATFORM_ARCHITECTURE.md): this document stays the record of the system as built.

## 1. Goal

Today the company calculates and manages salaries in Excel. This system replaces that process. It:

- keeps each employee's compensation (CTC), salary structure and revisions, each revision approved before it takes effect;
- calculates the full **salary breakdown** with an India statutory engine: earnings, PF, ESI, Professional Tax and TDS (income tax deducted at source);
- runs **monthly payroll**: inputs, computation, review, a single approval, then a lock;
- exports a **payroll register (Excel)** and a **per-employee salary breakdown (Excel + PDF)**.

### Decisions taken in planning

| # | Decision | Choice |
|---|---|---|
| D1 | Calculation model | **India statutory engine** (PF, ESI, PT, TDS). The parameters are data, versioned by financial year, not hard-coded. |
| D2 | Scope | **Compensation management + monthly payroll** (loss-of-pay, arrears, lock). No attendance module. |
| D3 | Countries | **India only, extensible.** The engine is organised per country; non-India employees stay in HR records with no payroll. |
| D4 | TDS | **Old and new regimes, plus declarations.** Projected annual tax is spread over the remaining months. Proof verification and Form 16 come later. |
| D5 | Run approval | **Single approval** by a **Finance Manager**. The approver can never be the preparer. |
| D6 | Run scope | **One org-wide run per month.** Scoped users enter inputs for, view and export only their own employees. |
| D7 | Jobs | **Solid Queue** (Postgres-backed), running as a separate worker. |
| D8 | Data entry | **HR enters tax declarations for employees.** No employee self-service yet. |
| D9 | Migration | **One-time Excel import** (validate first, then commit). No ongoing bulk upload. |
| D10 | Exports | **Payroll register (.xlsx)** and **salary breakdown (.xlsx and .pdf)**. Payslips later. |
| D11 | Tenancy / scale | **Single company**, designed for **5,000+ employees**. |
| D12 | Hosting | **Local application.** Runs on one machine via `bin/dev` or Docker Compose. Source is kept in git; there is no CI server or cloud deployment; `bin/check` is the quality gate. |

## 2. Current state (2026-12-19)

**Phases 0–5 are built.** The sections below were written as the target design. The build follows them, with the
choices recorded in the decision log (§13).

| Area | State |
|---|---|
| Employees | Statutory master: joining/leaving dates, PAN and bank account (encrypted, masked), UAN, ESI number, work state, IFSC, PF opt-out, tax regime |
| Compensation | Component master, versioned structures with a live preview, CTC revisions with maker-checker approval, back-dated revisions paid as arrears |
| Breakdown | Screen, **.xlsx and .pdf**, per employee or in bulk (async), with PF / ESI / PT / estimated TDS and net pay |
| Statutory | FY rule sets as validated JSON (draft → active → retired). FY 2026-27 is seeded with **unverified** defaults ([statutory/FY2026-27.md](statutory/FY2026-27.md)) |
| Payroll | Monthly runs: LOP and one-off inputs, batched computation, summary and variance, Finance approval, DB-level lock, **payroll register .xlsx**, payslip PDF, reconciliation against an Excel sheet |
| Migration | One-time import from the app's own .xlsx template (dry run, then all-or-nothing commit) |
| Operations | Solid Queue worker, 7-day export retention, `bin/backup` / `bin/restore` (drill passed) |
| Still open | Finance sign-off of statutory values (Q8), golden cases from HR's workbook (Q1), parallel run before go-live |

## 3. System context

```mermaid
flowchart LR
  HR[HR Admin / Manager / Executive] --> SPA
  FIN[Finance Manager] --> SPA
  AUD[Auditor] --> SPA
  SPA[React SPA] -- JSON over HTTPS, session cookie --> API[Rails API]
  API --> PG[(PostgreSQL<br/>data + Solid Queue + Active Storage metadata)]
  API -- enqueue --> Q[[Solid Queue]]
  W[Worker: payroll compute,<br/>exports, import] --> PG
  Q --> W
  W --> FS[(File storage<br/>local disk)]
  API -- signed, expiring download --> FS
  XL[Legacy Excel workbooks] -. one-time import .-> W
```

### Containers / deployables

| Unit | Tech | Notes |
|---|---|---|
| `frontend` | React 19 + Vite + TS | Vite dev server on :5173; proxies `/api` to the API. |
| `backend` (web) | Rails 8.1 API + Puma | :3000. Stateless. |
| `worker` | Same image, `bin/jobs` (Solid Queue) | Runs payroll computation, Excel/PDF generation and the import. Scale it separately from web. |
| `db` | PostgreSQL 17 | Holds application data, the Solid Queue tables and Active Storage metadata. |
| storage | Active Storage on local disk (`backend/storage/`) | Generated exports, kept for a limited time. |

## 4. Backend module design

```
app/
  models/            Employee, Compensation, SalaryComponent, SalaryStructure, StructureComponent,
                     StatutoryRuleSet, TaxDeclaration, PayrollRun, PayrollInput, PayrollEntry,
                     PayrollLineItem, ExportFile, …
  policies/          Pundit (default deny). One policy per aggregate, as in Phase 0.
  lib/access_control Matrix, ScopeResolver, Seeder (existing)
  domain/payroll/
    engine.rb                 Payroll::Engine.compute(context) → Result (pure, no DB writes)
    context.rb                Immutable input: employee snapshot, compensation, period, inputs, YTD, rule set
    result.rb                 Line items + calculation trace
    breakdown.rb              CTC → annual/monthly components (from structure rules)
    proration.rb              paid days, LOP, joining/leaving, mid-month revisions
    countries/india/
      provident_fund.rb       EPF/EPS employee + employer, wage ceiling option
      esi.rb                  eligibility threshold, contribution periods
      professional_tax.rb     state slab tables (data), special months
      income_tax.rb           old/new regime slabs, standard deduction, rebate, surcharge, cess
      tds_projection.rb       YTD + current + projected months → monthly TDS
  services/
    compensations/            propose, approve (maker-checker, existing pattern)
    payroll_runs/             create, compute (enqueue), approve+lock, reopen-not-allowed
    exports/                  register_xlsx, breakdown_xlsx, breakdown_pdf
    imports/legacy_excel/     parse, validate, commit
  jobs/                       ComputePayrollRunJob, ComputePayrollBatchJob, GenerateExportJob, ImportJob
```

**Principles**

1. **The engine is a pure function.** `Payroll::Engine.compute(context)` reads nothing from the database and writes
   nothing. The same inputs always give the same outputs. This makes it unit-testable against "golden"
   expected results taken from the current Excel sheets, and lets HR preview a calculation without saving it.
2. **Statutory parameters are data.** Rates, ceilings, thresholds, PT slabs and tax slabs live in
   `statutory_rule_sets` (JSONB with a validated schema), one per financial year (FY). Budget or state changes mean a new
   rule-set version, not a code deploy.
3. **Everything is snapshotted.** Each payroll entry stores the employee attributes, compensation id, structure
   version, rule-set version, inputs and a **calculation trace** (which rule produced each amount, from which base).
   A locked run can be re-explained years later.
4. **Locked means locked.** Once a run is approved, its entries can't be changed (a database trigger plus model
   read-only). Corrections go into the next month as **arrears**.
5. **Money** is `decimal(14,2)` and Ruby `BigDecimal`, never floats. Each component has a rounding rule (default:
   nearest rupee). Statutory components follow the rounding in their rule set.

## 5. Data model (target)

```mermaid
erDiagram
  EMPLOYEES ||--o{ COMPENSATIONS : "CTC history"
  SALARY_STRUCTURES ||--o{ STRUCTURE_COMPONENTS : defines
  SALARY_COMPONENTS ||--o{ STRUCTURE_COMPONENTS : "used in"
  SALARY_STRUCTURES ||--o{ COMPENSATIONS : "applied by"
  EMPLOYEES ||--o{ TAX_DECLARATIONS : "per FY"
  STATUTORY_RULE_SETS ||--o{ PAYROLL_RUNS : "parameters"
  PAYROLL_RUNS ||--o{ PAYROLL_INPUTS : "LOP / one-offs"
  PAYROLL_RUNS ||--o{ PAYROLL_ENTRIES : "one per employee"
  EMPLOYEES ||--o{ PAYROLL_ENTRIES : paid
  PAYROLL_ENTRIES ||--o{ PAYROLL_LINE_ITEMS : "component amounts"
  USERS ||--o{ EXPORT_FILES : requests
```

| Table | Key columns | Notes |
|---|---|---|
| `employees` (extended) | `date_of_joining`, `date_of_leaving`, `pan`🔒, `uan`, `esi_number`, `work_state`, `bank_account_number`🔒, `ifsc`, `pf_opted_out`, `tax_regime` | 🔒 = Active Record Encryption; deterministic encryption for PAN so it can be looked up. |
| `salary_components` | `code`, `name`, `kind` (earning / deduction / employer_contribution / reimbursement), `taxable`, `prorate_on_lop`, `pf_wage`, `esi_wage`, `display_order`, `rounding` | The master list: Basic, HRA, Special Allowance, LTA, Employer PF, Gratuity… |
| `salary_structures` (reworked) | `name`, `country_code`, `version`, `active`, `ctc_includes_employer_contributions` | Versioned. Editing an in-use structure creates a new version. |
| `structure_components` | `structure_id`, `component_id`, `calc_type` (percent_of_ctc / percent_of_component / fixed / balancing / statutory), `value`, `base_component_id`, `min`, `max` | No free-form formulas, for safety and testability. `balancing` (Special Allowance) takes whatever is left. |
| `compensations` (replaces `salaries`) | `employee_id`, `annual_ctc`, `structure_id`, `effective_from`, `status` (pending/approved), `created_by`, `approved_by` | Keeps the existing maker-checker and audit rules. Existing rows are migrated. |
| `statutory_rule_sets` | `country_code`, `financial_year`, `version`, `status` (draft/active/retired), `params` JSONB | Validated by a JSON schema. Has its own permission (`statutory_settings.manage`). Fully audited. |
| `tax_declarations` | `employee_id`, `financial_year`, `regime`, `items` JSONB (category, amount), `rent_paid`, `metro_city`, `entered_by` | Entered by HR (D8). Categories come from the rule set, so labels track the law in force that FY. |
| `payroll_runs` | `period` (first of month), `status`, `rule_set_id`, `prepared_by`, `approved_by`, `approved_at`, `totals` JSONB, `progress` | Unique per period. Statuses below. |
| `payroll_inputs` | `run_id`, `employee_id`, `lop_days`, `items` JSONB (one-off earnings/deductions, arrears) | Scoped users can only touch inputs for employees in their scope. |
| `payroll_entries` | `run_id`, `employee_id`, `paid_days`, `gross`, `total_deductions`, `net_pay`, `employer_cost`, `snapshot` JSONB, `trace` JSONB, `status`, `error` | Unique on (run, employee). Read-only after lock. |
| `payroll_line_items` | `entry_id`, `component_code`, `kind`, `amount`, `taxable` | Normalised so registers and year-to-date (YTD) figures come from SQL aggregation. |
| `export_files` | `kind`, `params`, `status`, `requested_by`, `row_count`, `expires_at`, Active Storage attachment | Downloads are permission-checked and audited. The file expires after N days. |

**Payroll run states (single approval, D5)**

```mermaid
stateDiagram-v2
  [*] --> draft: HR creates run for period
  draft --> computing: compute (enqueue)
  computing --> computed: all batches done
  computing --> failed: batch error
  failed --> computing: recompute
  computed --> computing: inputs changed → recompute
  computed --> approved: Finance Manager approves (≠ preparer) → LOCKED
  approved --> [*]
```

## 6. Access control changes

The Phase 0 model stays: roles, scopes and designations remain separate, and everything is denied unless granted
([ACCESS_CONTROL.md](ACCESS_CONTROL.md)). New permissions:

| Permission | Purpose |
|---|---|
| `salary_components.manage` | Edit the component master list |
| `statutory_settings.manage` | Create and activate FY rule sets |
| `tax_declarations.read` / `tax_declarations.manage` | View or enter declarations (scoped) |
| `payroll.read` | View runs and entries (entries scoped) |
| `payroll.inputs` | Enter LOP and one-off items (scoped) |
| `payroll.prepare` | Create and compute a run (needs org-wide access, D6) |
| `payroll.approve` | Approve and lock a run (needs org-wide access; approver ≠ preparer) |

`salaries.*` are renamed in meaning to compensation (CTC revisions). The keys stay the same so the existing policies
and tests keep working.

| Role | New grants |
|---|---|
| Super Admin | all |
| HR Admin | all new permissions except `payroll.approve` (keeps maker ≠ checker by role) |
| HR Manager | `tax_declarations.*`, `payroll.read`, `payroll.inputs` |
| HR Executive | `tax_declarations.read`, `payroll.read`, `payroll.inputs` |
| **Finance Manager** | `payroll.read`, **`payroll.approve`**, `tax_declarations.read`, **plus `organization.access_all`** (an org-wide run can't be approved by someone who can't see all of it). It still has no other write permissions. |
| Department Head | `payroll.read` (own scope; net pay only, statutory detail hidden), *to be confirmed* |
| Auditor | `payroll.read`, `tax_declarations.read` (org-wide, read-only) |

This changes the Phase 0 matrix: Finance Manager stops being country-scoped. The country-restriction specs will switch
to a scoped HR Manager.

**Exports follow the same rules as lists.** A scoped user's register contains only their own employees. The
department, country and statutory totals are computed from the scoped rows.

## 7. Payroll computation

### 7.1 Per-employee pipeline (`Payroll::Engine`)

1. **Resolve the compensation** in force during the period. If a revision takes effect mid-month, the month is split
   into two segments, each prorated.
2. **Breakdown:** annual CTC → component amounts using the structure rules. If
   `ctc_includes_employer_contributions` is set, employer PF and gratuity are taken out of CTC first. Then ÷ 12 for
   the monthly figures.
3. **Proration:** paid days = days in the period − LOP − days before joining or after leaving. The basis (calendar
   days, fixed 30 or working days) is a rule-set parameter.
4. **Statutory deductions and contributions:**
   - **PF**: employee and employer shares on PF wages, with an optional wage ceiling and an employer EPS/EPF split.
   - **ESI**: applies when gross is at or below the threshold, and stays fixed for the whole contribution period.
   - **PT**: slab by `work_state`, including any state-specific month adjustments.
   - **TDS**: projected annual taxable income = YTD actual + this month + the remaining months projected at the current rate
     (or the declared amounts). Tax is calculated under the chosen regime (slabs, standard deduction, rebate,
     surcharge, cess, and exemptions from declarations under the old regime). Monthly TDS = (annual tax − TDS
     deducted YTD) ÷ remaining months, never below zero.
5. **One-off inputs and arrears** from `payroll_inputs`.
6. **Totals:** gross, total deductions, net pay and employer cost. Every line item records its trace.

### 7.2 Running at scale (5,000+ employees, D11)

- `ComputePayrollRunJob` splits the eligible employees into batches of about 250 and enqueues `ComputePayrollBatchJob`s.
  Batches run in parallel across workers.
- Each batch loads its context in bulk (compensations, inputs and YTD line-item totals in a few queries; no N+1) and
  upserts entries. Recomputing is **idempotent**: an entry is replaced if it exists.
- Progress (`computed / total`) lives on the run. The UI polls it. One failing employee marks only that entry
  as `error`. Approval is blocked while any entry is in error.
- YTD figures come from an indexed aggregate over locked runs in the same FY
  (`payroll_line_items` joined to `entries` and `runs`, index on `(employee_id, run period)`).
- Target: a 5,000-employee run computes in **under 5 minutes** on 2 workers (benchmark task in TASKS.md).

## 8. Exports

| Export | Format | Contents | Generated |
|---|---|---|---|
| **Payroll register** | .xlsx | Sheet 1 has one row per employee: code, name, department, designation, state, paid days, LOP, one column per earning, gross, one column per deduction, total deductions, net pay, employer contributions, CTC. Department subtotals and a grand total. Sheet 2 has a summary by department and country. Sheet 3 has statutory totals (PF, ESI, PT and TDS, for the challans). | Async job → `export_files` → download link |
| **Salary breakdown** | .xlsx and .pdf | Per employee: CTC, structure, and each component monthly and annual (earnings, deductions, employer contributions). For a run month: the computed actuals with paid days, LOP, arrears and the TDS working. Can be generated in bulk for a filtered set (one PDF per employee, zipped). | Single employee: synchronous. Bulk: async |

- **Libraries:** `caxlsx` for Excel (styles, number formats, frozen headers, formulas for totals). For more than about
  20k rows we switch to streaming. `prawn` + `prawn-table` for PDFs (pure Ruby, no headless Chrome needed in the containers).
- **Safety:**
  - Cells are written as typed values, with no formula injection from user text.
  - PAN and bank account numbers are masked unless the user holds `payroll.approve` or HR Admin.
  - Files expire (default 7 days).
  - Every generation and download is audited.

## 9. One-time Excel migration (D9)

`bin/rails import:legacy[path.xlsx] DRY_RUN=1` then `COMMIT=1`, using `roo` to read the workbook.

1. **Map** the columns from their workbook to employees, compensations and declarations. The mapping file goes in
   the repo, written once their sample workbook is provided.
2. **Validate** each row (PAN format, duplicate codes, department and designation exist, CTC > 0, structure
   resolves) and write an **error report .xlsx** listing each problem row and reason.
3. **Commit** everything in one transaction, as approved compensations created by a system import user, with an
   audit entry per row.
4. **Parallel run:** for 1–2 months, compute payroll in the system alongside Excel. A reconciliation report shows
   per-employee differences per component. Go-live needs zero unexplained differences.

## 10. Frontend additions

New pages and sections, all behind permission-driven routes as in Phase 0:

- **Employee detail:**
  - Statutory tab (PAN, UAN, state, bank details, masked)
  - Compensation tab (CTC history, propose a revision, breakdown preview, export breakdown)
  - Tax declarations tab (per FY)
- **Salary components** and **Salary structures** editors, with a live breakdown preview for a sample CTC.
- **Statutory settings:** FY rule sets with validated forms and diff and activate actions.
- **Payroll runs:**
  - list
  - run detail: progress bar, totals, variance against last month, per-employee table with drill-down to the
    trace, inputs grid (LOP, one-offs), Compute / Approve actions
- **Exports centre:** request an export, follow its status, download.
- **Data:** server-side paginated tables throughout (5,000+ rows), and number formatting in Indian grouping
  (`en-IN`, ₹).

## 11. Cross-cutting concerns

| Concern | Approach |
|---|---|
| PII | Active Record Encryption for PAN and bank account numbers. Masked in JSON unless permitted. `filter_parameters` extended. |
| Auth | httpOnly, SameSite=Strict encrypted session cookie; server-side sessions (digest only) with 12 h TTL / 2 h idle; sign out here or everywhere; `X-Requested-With` required on writes; sign-in rate limit. |
| Audit | All payroll actions: compute, recompute, approve, input changes, rule-set activation, exports, downloads. The audit log is partitioned by month once volume grows. |
| Integrity | Unique (run, employee). DB trigger rejects updates to entries of approved runs. Check constraints on money ≥ 0 where it applies. |
| Observability | Rails logs, job metrics (duration, failures), and a health endpoint that includes queue latency. |
| Backups | `bin/backup` / `bin/restore` (pg_dump + `storage/`), scheduled locally. A restore drill before go-live. |
| Quality gate | `bin/check` at the root: backend `bin/ci` (rspec, rubocop, bundler-audit, brakeman) + frontend `pnpm check` (oxlint, tsc, vitest, build). |

## 12. Open questions for HR / Finance

These don't block design, because each is a setting, but they must be answered before go-live and before the golden
test cases are written.

1. **Sample workbook:** the current Excel salary sheet and payroll register (anonymised), so we can map columns and
   build golden test cases.
2. **PF:** on actual Basic or capped at the statutory wage ceiling? Is employer PF inside CTC? How many employees
   have voluntary PF or have opted out?
3. **ESI:** how many employees are under the threshold, and in which states?
4. **Professional Tax:** which states do employees work in?
5. **LOP basis:** calendar days, fixed 30 days or working days? What are the payroll cut-off date and pay date?
6. **Other components:** gratuity inside CTC? Statutory bonus? Labour Welfare Fund? Reimbursements (fuel,
   phone) and how they are taxed?
7. **Leavers:** is full-and-final settlement in scope, or done outside the system for now?
8. **Law changes to verify:** the statutory parameters for FY 2026-27 must be checked by Finance or a payroll
   consultant before go-live, in particular:
   - whether the new Income-tax Act's section numbering and limits apply to declarations from April 2026;
   - the new labour codes' definition of "wages" (minimum Basic share), which affects PF and gratuity bases.

   The engine treats all of these as rule-set data, so answers change configuration, not code.

## 13. Decision log

| Date | Decision |
|---|---|
| 2026-12-19 | Build choices: statutory values seeded as unverified **standard defaults** until Finance signs off; the one-time import uses the app's **own .xlsx template** (not a mapping of HR's workbook); sessions are **httpOnly cookies** (JWT removed); PII visibility is its own permission `employees.pii.read`. |
| 2026-12-19 | D1–D12 above; Finance Manager becomes org-wide with `payroll.approve`; Solid Queue; caxlsx and prawn for exports; engine as a pure function with rule sets as data. |
