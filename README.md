# Salary Assessment

An HR and India payroll app that replaces the Excel workflow: employees and their statutory details, versioned salary
structures, CTC revisions with approval, salary breakdowns (screen, **Excel and PDF**), PF / ESI / Professional Tax /
TDS, monthly payroll runs with Finance approval and locking, and the **payroll register in Excel**. Access is
controlled by roles, designations and department/country scopes.
See the [Docs](#docs) table below for architecture, roadmap and tasks.

![Product tour: from a payroll spreadsheet to computing, approving and exporting payroll in the app](docs/media/product-tour.gif)

*A 44-second product tour, made with an AI animation tool from the app's real screens and demo data.*

## For reviewers

| Start here | What it shows |
|---|---|
| [docs/media/product-tour.gif](docs/media/product-tour.gif) | A 44-second tour: payroll in Excel, then the month in the app from computing to approval, exports and access control |
| [docs/REQUIREMENTS.md](docs/REQUIREMENTS.md) | The original brief, the questions asked and the answers given, and what's out of scope and why |
| [docs/AI_WORKFLOW.md](docs/AI_WORKFLOW.md) | How it was built with AI tools: method, the prompts, who decided what, how output was checked, and how the commit history was made |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | The system as built, with its decision log |
| [docs/PLATFORM_ARCHITECTURE.md](docs/PLATFORM_ARCHITECTURE.md) | The complete product, marking what exists and what is new |
| [docs/TRADEOFFS_AND_PERFORMANCE.md](docs/TRADEOFFS_AND_PERFORMANCE.md) | The main trade-offs, the benchmark results and known limits |
| [docs/TASKS.md](docs/TASKS.md) | Phases and tasks with acceptance criteria and their status |

**Tests:** 1,062 backend unit examples at 100% line and branch coverage (enforced), 92 request specs and 76
frontend tests. `bin/check` runs everything: tests, coverage gate, linters and security scans.

> **Statutory values are unverified.** The FY 2026-27 PF, ESI, PT and income-tax parameters are the app's standard
> defaults. Finance must check them before the first real payroll: [docs/statutory/FY2026-27.md](docs/statutory/FY2026-27.md).

| Part | Stack |
|---|---|
| `backend/` | Rails 8.1 API, PostgreSQL, Pundit, Solid Queue, caxlsx (Excel), Prawn (PDF), RSpec |
| `frontend/` | React 19, Vite, TypeScript, MUI 9 + MUI X DataGrid, React Router, Vitest |

## Run locally (recommended)

Needs Ruby, Node and pnpm (versions in `../.mise.toml`) and a local PostgreSQL that your OS user can reach over
its socket.

```bash
bin/setup        # once: install gems + packages, create/migrate/seed the database
bin/dev          # start API (:3000) + job worker + SPA (:5173) → open http://localhost:5173
bin/check        # quality gate for both apps (tests, lint, security, typecheck, build)
```

`bin/setup --reset` drops and re-seeds the database. The seed computes payroll runs for April–December 2026
(April–November approved by Finance, December waiting for approval).

The **job worker** (`backend/bin/jobs`, Solid Queue) computes payroll runs and builds bulk exports. `bin/dev` starts
it; without it, runs stay in "computing" and exports in "pending".

### Everyday operations

| Task | How |
|---|---|
| Import employees from Excel (one-time) | Sidebar → **Import employees**: download the template, dry run, commit. Or `cd backend && bin/rails "import:legacy[file.xlsx]" COMMIT=1 ACTOR=hradmin@example.com` |
| Back up | `bin/backup` → `backups/<timestamp>/` (database dump + generated files + checksums) |
| Restore | `bin/restore backups/<timestamp>` (asks for confirmation; replaces the database) |
| Benchmark payroll | `cd backend && RAILS_ENV=test bin/rails perf:payroll N=10000` |

## Run with Docker (alternative)

```bash
docker compose up --build      # Postgres (:5433) + API (:3000) + SPA (:5173)
docker compose down            # stop (add -v to wipe the database volume)
```

Compose also runs the `worker` service. The Docker database is separate from the local one; on start the backend
re-runs the (idempotent) seed if the database is from an older version of the app. Don't run `bin/dev` and Docker at the same time; both use ports 3000 and 5173.

The seed data includes one demo user per role. Every demo user has the password
`Password123!`. Try the maker-checker flow: HR Admin computes a run, Finance approves it.

| Email | Role | Scope |
|---|---|---|
| superadmin@example.com | Super Admin | organization-wide |
| hradmin@example.com | HR Admin | organization-wide |
| hrmanager@example.com | HR Manager | country IN |
| hrexec@example.com | HR Executive | Engineering ∩ IN |
| finance@example.com | Finance Manager (approves payroll) | organization-wide |
| depthead@example.com | Department Head | Engineering |
| auditor@example.com | Auditor | organization-wide |

## Docs

| | System | Backend | Frontend |
|---|---|---|---|
| Architecture | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | [backend/docs/ARCHITECTURE.md](backend/docs/ARCHITECTURE.md) | [frontend/docs/ARCHITECTURE.md](frontend/docs/ARCHITECTURE.md) |
| Tasks | [docs/TASKS.md](docs/TASKS.md) (overview) | [backend/docs/TASKS.md](backend/docs/TASKS.md) | [frontend/docs/TASKS.md](frontend/docs/TASKS.md) |
| Platform blueprint | [docs/PLATFORM_ARCHITECTURE.md](docs/PLATFORM_ARCHITECTURE.md): the complete product (onboarding, self-service, multi-country payroll, payments), marking what exists and what is new | | |
| Approach | [docs/REQUIREMENTS.md](docs/REQUIREMENTS.md), [docs/AI_WORKFLOW.md](docs/AI_WORKFLOW.md), [docs/TRADEOFFS_AND_PERFORMANCE.md](docs/TRADEOFFS_AND_PERFORMANCE.md) | | |
| Other | [docs/ROADMAP.md](docs/ROADMAP.md), [docs/ACCESS_CONTROL.md](docs/ACCESS_CONTROL.md), [docs/statutory/FY2026-27.md](docs/statutory/FY2026-27.md) | | |
