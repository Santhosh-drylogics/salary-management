# Roadmap

How the build is ordered so that something usable ships at each step. The salary breakdown export comes early,
payroll runs follow, and go-live comes after a parallel run against Excel.
Architecture: [ARCHITECTURE.md](ARCHITECTURE.md). Tasks: [TASKS.md](TASKS.md) → [backend](../backend/docs/TASKS.md) / [frontend](../frontend/docs/TASKS.md).

```mermaid
flowchart LR
  P0[Phase 0 ✅<br/>Access control,<br/>Docker] --> P1[Phase 1 ✅<br/>Foundations]
  P1 --> P2[Phase 2 ✅<br/>Compensation &<br/>breakdown export]
  P2 --> P3[Phase 3 ✅<br/>India statutory<br/>engine + TDS]
  P3 --> P4[Phase 4 ✅<br/>Monthly payroll runs<br/>+ register export]
  P4 --> P5[Phase 5 ◐<br/>Migration, parallel<br/>run, go-live]
  P5 --> L[Later<br/>payslips, Form 16,<br/>bank file, US]
```

| Phase | Outcome | Exit criteria |
|---|---|---|
| **0 ✅ Done** | RBAC, designations, scopes, audit, SPA shell, Docker Compose | 114 backend and 12 frontend tests passing |
| **1 ✅ Foundations** | Local quality gate, jobs, file storage, payroll-ready employee master, PII encryption, updated permission matrix, hardened auth | `bin/check` green; worker started by `bin/dev`; worker runs in Compose; PAN and bank numbers encrypted and masked; new permissions seeded and tested |
| **2 ✅ Compensation & breakdown** | Component master, versioned structures, CTC revisions (maker-checker), breakdown calculation, **salary breakdown export (.xlsx + .pdf)** | HR can set up a structure, give an employee a CTC, and download a correct breakdown in both formats; old `salaries` data migrated |
| **3 ✅ Statutory engine** (built; Finance sign-off and golden cases pending) | FY rule sets as data; PF, ESI, PT, income tax (both regimes); declarations entered by HR; TDS projection; the breakdown shows deductions and net pay | Golden test cases (from HR's Excel) match to the rupee; rule set editable and audited; Finance has signed off the FY 2026-27 parameters |
| **4 ✅ Payroll runs** (10k employees in 15 s) | Monthly run: inputs (LOP, one-offs, arrears), batched computation, review and variance, Finance approval and lock, **payroll register export (.xlsx)**, exports centre | A full month can run end-to-end; locked runs immutable; 5,000-employee run computes in under 5 minutes; register totals match the sum of entries |
| **5 ◐ Migration & go-live** (tools built; parallel run and sign-offs pending) | One-time Excel import; 1–2 month parallel run with a reconciliation report; security review; local backups and restore | Zero unexplained differences in the parallel run; restore drill passed; HR and Finance sign off |
| **Later** | Payslip PDFs, proof verification, Form 16 / 24Q, bank transfer file, employee self-service, full-and-final settlement, US payroll | Prioritised after go-live |

## Critical path and risks

| Risk | Mitigation |
|---|---|
| Statutory rules wrong or out of date (new Income-tax Act, labour-code wage definition) | Parameters are data; a Finance or consultant review is a Phase 3 exit criterion; golden tests come from real past payrolls |
| No sample Excel yet, so the migration and golden tests are blocked | Ask for it now (open question 1). Phases 1–2 don't depend on it |
| Calculation differences found late | A parallel run is required before go-live; the reconciliation report shows differences per component |
| Performance at 5,000+ employees | Batched jobs, bulk loading, a benchmark task in Phase 4 using 10k synthetic employees |
| Changing the Finance role (now org-wide) weakens least privilege | Finance still has no write permissions except `payroll.approve`; every approval and export is audited |
