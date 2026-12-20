# Task Overview (cross-app)

Detailed tasks live with each app:

- **Backend:** [backend/docs/TASKS.md](../backend/docs/TASKS.md) (`BE-x.y`)
- **Frontend:** [frontend/docs/TASKS.md](../frontend/docs/TASKS.md) (`FE-x.y`)

This page shows how the two line up per phase, plus what is blocked. Phases: [ROADMAP.md](ROADMAP.md).

**Definition of done (any task):** tests written · `bin/check` green at the repository root · docs and task status
updated · `bin/dev` still starts the full application. This is a local application with no CI server
server; `bin/check` is the quality gate.

## Phase map

| Phase | Backend | Frontend | User-visible result |
|---|---|---|---|
| 0 ✅ | done | done | Access control, admin pages, audit log |
| 1 ✅ Foundations | BE-1.1 – 1.7 | FE-1.0 – 1.6 | Statutory employee fields (masked), jobs and file downloads, hardened login |
| 2 ✅ Compensation | BE-2.1 – 2.8 | FE-2.1 – 2.5 | **Salary breakdown in Excel and PDF**, structure editor, CTC revisions |
| 3 ✅ Statutory | BE-3.1 – 3.12 | FE-3.1 – 3.3 | Breakdown with PF / ESI / PT / TDS and net pay; FY settings; declarations |
| 4 ✅ Payroll | BE-4.1 – 4.9 | FE-4.1 – 4.6 | Monthly runs, Finance approval and lock, **payroll register Excel** |
| 5 ◐ Go-live | BE-5.1 – 5.5 | FE-5.1 – 5.2 | Data imported from Excel, parallel run reconciled, backups |
| 6 ✅ Unit coverage | BE-6.1 – 6.7 | – | Unit suite alone at 100% lines and branches; 7 bugs found and fixed |
| 7 ✅ DRY refactor | BE-7.1 – 7.5 | FE-7.1 – 7.4 | Same behaviour, less repeated code; state list served by the API |

## Status (2026-12-19)

Phases 1–4 are built and verified, end to end in `bin/dev`. For Phase 5, the import, the reconciliation report,
backups (restore drill passed) and the security checks (Brakeman, bundler-audit) are done. What remains needs HR and
Finance:

1. Finance verifies the FY 2026-27 statutory values and activates a signed-off version
   ([statutory/FY2026-27.md](statutory/FY2026-27.md)). Until then, every breakdown and run shows "unverified".
2. HR shares a past month's workbook, so golden test cases can be written (Q1).
3. A 1–2 month parallel run against Excel, using **Reconcile** on the run page.

## Suggested order (vertical slices)

Each pair is built together so that every slice is usable end-to-end in `bin/dev`.

1. FE-1.0 (Minimals-style theme + re-skin) → BE-1.1 + FE-1.1 (quality gates) → BE-1.7 + FE-1.6 (permissions v2 + statutory fields; also needs BE-1.4, BE-1.5)
2. BE-1.2 → BE-1.3 + FE-1.4 (jobs and downloads) · BE-1.6 + FE-1.5 (auth) · FE-1.2, FE-1.3 (shared UI)
3. BE-2.1 + FE-2.1 → BE-2.2/2.3/2.5 + FE-2.2 → BE-2.4 + FE-2.3 → **BE-2.6/2.7 + FE-2.4 (first export milestone)** → BE-2.8 + FE-2.5
4. BE-3.1 + FE-3.1 → BE-3.2/3.3 → BE-3.4–3.7 → BE-3.8 + FE-3.2 → BE-3.9 → BE-3.10 + FE-3.3 → BE-3.11/3.12
5. BE-4.1/4.2 + FE-4.1 → BE-4.3 + FE-4.2 → BE-4.4/4.5/4.7 + FE-4.3/4.4 → BE-4.6 → **BE-4.8 + FE-4.6/4.5** → BE-4.9
6. BE-5.1/5.2 → BE-5.3 → parallel run → BE-5.4, BE-5.5, FE-5.1, FE-5.2

## Blocked (open questions, root ARCHITECTURE.md §12)

| Question | Blocks |
|---|---|
| Q1 sample workbook | BE-3.11 golden tests, BE-5.1 mapping, BE-5.2 import |
| Q2 PF policy | BE-3.4 |
| Q3 ESI coverage | BE-3.5 |
| Q4 PT states | BE-3.6 |
| Q5–Q7 LOP basis, other components, leavers | rule-set seed values (BE-3.12) |
| Q8 FY 2026-27 law verification | BE-3.12 sign-off, Phase 3 exit |
