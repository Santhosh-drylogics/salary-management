# Trade-offs and performance

The main choices made while building Salary Assessment, what each one costs, and how the system performs. The
decisions themselves are logged in [ARCHITECTURE.md](ARCHITECTURE.md) (§1 and §13); this document explains the
reasoning. Requirements: [REQUIREMENTS.md](REQUIREMENTS.md).

## 1. Trade-offs

### Architecture

| Choice | Alternative | Why this one | What it costs |
|---|---|---|---|
| **One Rails API (modular monolith) + a React SPA** | Separate services per area | A payroll approval and its lock must be one database transaction; one codebase is faster to build and test in the time available | Modules share one database; boundaries are kept by convention (services, policies), not by the network. [PLATFORM_ARCHITECTURE.md](PLATFORM_ARCHITECTURE.md) §2.1 names the three parts worth splitting out later |
| **Payroll engine as a pure function** (no database, no clock) | Calculation inside models and callbacks | The same inputs always give the same result: tested quickly without a database, previewed without saving, explained later from its trace | All inputs have to be gathered into a context object first, which takes more code than querying as you go |
| **Statutory values as data** (versioned JSON rule sets per financial year) | Rates and slabs in code | A budget or state change becomes a new, audited rule set, not a deployment | The rule-set format needs its own validation and editor; values outside the format still need code |
| **Fixed calculation types** for salary components (percent of CTC, percent of a component, fixed, balancing) | Free-form formulas | Safe (nothing to evaluate) and fully testable | Unusual pay rules need a new type in code |
| **Snapshot and calculation trace on every payroll entry** | Recompute when asked | A locked run can be explained years later, even after structures and rules have changed | More storage per entry (JSON per employee per month) |
| **Approved runs locked by database triggers**, as well as in the app | Application checks only | Even a console session or a bug can't change approved payroll | Corrections must go into a later month as arrears; a wrong run can't simply be edited |
| **Solid Queue** (jobs stored in PostgreSQL) | Sidekiq and Redis | One less service to run in a local application; jobs commit in the same database | Lower throughput ceiling than Redis; fine at 5,000–10,000 employees a month |
| **Excel with caxlsx, PDF with prawn** | Headless Chrome rendering HTML | Pure Ruby: no browser in the containers, fast and predictable | PDF layout is written in code, so design changes take more effort than editing HTML |
| **One-time import from the app's own .xlsx template** | Mapping HR's existing workbook | No sample workbook was available; a fixed template can be validated strictly (dry run, then all-or-nothing) | HR has to copy their data into the template once |

### Security and access

| Choice | Alternative | Why this one | What it costs |
|---|---|---|---|
| **httpOnly, SameSite=Strict cookie sessions**, stored server-side | JWT in the browser (the first version) | The browser's JavaScript can't read the session; sessions can be revoked ("sign out everywhere") | Needs CSRF protection (the `X-Requested-With` header on writes) and a session table |
| **Authorization checked in controllers and again in services** | Controllers only | A job, console or another service can't bypass the rules | Each rule is evaluated twice on a request; the policies are shared, so it's not duplicated code |
| **404 for records outside a user's scope**, 403 for a missing permission | 403 for both | Doesn't reveal that an employee exists in another department or country | Debugging "why can't I see this?" is harder; the audit log records the denial |
| **Deterministic encryption for PAN** | Randomised encryption | PAN must stay unique and searchable | Equal PANs produce equal ciphertexts; bank account numbers use the stronger randomised mode |
| **Finance Manager made organisation-wide** to approve payroll | Keep Finance country-scoped | Someone approving the whole run must be able to see all of it | Wider read access for Finance; offset by no write permissions except approval, and every approval being audited |
| **Maker ≠ checker by rule**, not by role | Separate proposer and approver roles | Works for small HR teams where one role does both jobs | Two HR Admins could approve each other's changes; separating roles is a configuration change |

### Testing

| Choice | Alternative | Why this one | What it costs |
|---|---|---|---|
| **Pure unit tests by layer**: no database for domain, policies, serializers, controllers and jobs; a test database for models and services | Database-backed tests everywhere | Fast and focused; a guard fails any spec in the no-database layers that touches the database | Stubbed controller specs can drift from real behaviour, so 92 request specs test the real stack end to end |
| **100% line and branch coverage gate** on the unit suite alone | No gate, or counting request specs too | Every branch has a unit test that names its behaviour; the gate stops gaps coming back | Some tests exist mainly to cover a guard clause; coverage shows which code ran, not that it's correct |
| **A property test** (1,000 seeded random salaries) for the breakdown | Hand-picked examples only | Shows that components always add up to the total and are never negative | Uses a fixed seed, so it repeats the same 1,000 cases each run |

### Product scope

| Choice | Why | Cost |
|---|---|---|
| **India payroll only**, organised so other countries plug in | The time available went into one country done properly | US employees are kept as HR records without payroll |
| **Statutory values seeded as unverified defaults** | No Finance sign-off was available; waiting would have blocked the engine | Not usable for real payroll until Finance or a consultant verifies them |
| **Own Minimals-style MUI theme** | A modern look without a paid licence | A theme to maintain ourselves |
| **A local application with `bin/check` as the gate** | It's a local app; no CI server was needed | Nobody enforces the gate on push; it relies on running `bin/check` |

What was left out because of the time available is explained in [REQUIREMENTS.md](REQUIREMENTS.md) §6.

## 2. Performance

### 2.1 Measured results

The benchmark creates synthetic employees in the test database, computes a full payroll run and generates the
payroll register:

```bash
cd backend && RAILS_ENV=test bin/rails perf:payroll N=10000
```

| Measure | Target | Result |
|---|---|---|
| Compute a monthly run | 5,000 employees in under 5 minutes on 2 workers | **10,008 employees in 15.2 s** (one process, jobs run inline) |
| Database queries | No N+1 | **922 queries**, about 0.09 per employee |
| Errors | None | **0** |
| Payroll register .xlsx | Under 60 s | **5.0 s** |

Measured on a development machine. Real figures depend on hardware, but the run is about 20 times inside its
target.

### 2.2 What makes it fast

- **Batches:** `ComputePayrollRunJob` splits employees into batches of 250 (`BATCH_SIZE`), each its own job, so
  batches run in parallel across workers.
- **Bulk loading:** each batch loads compensations, inputs and year-to-date totals in a few queries, never one per
  employee.
- **Idempotent upserts:** recomputing replaces entries, so a retry or a recompute after input changes is safe.
- **Pure engine:** calculation does no I/O, so its cost is plain Ruby arithmetic on `BigDecimal`.
- **Isolated failures:** one employee's error marks only that entry; approval is blocked until it's fixed.
- **Year-to-date from SQL:** income-tax projection needs YTD totals. They come from aggregating normalised line items
  of locked runs, with indexes, not by loading past entries.

### 2.3 Elsewhere in the system

| Area | Approach |
|---|---|
| Lists | Paginated on the server everywhere (at most 100 rows a page, one shared `paginate` helper); filters and search run in SQL, inside the user's scope |
| Exports | The register and bulk breakdowns are background jobs; the browser polls their status and downloads when ready; files expire after 7 days |
| Indexes | On foreign keys, scope columns (department, country) and lookups (employee code, email, PAN); a unique index per run and employee |
| Frontend | Server-paged MUI DataGrid tables; reference lists (such as Indian states) cached once per session |
| Tests | 1,062 backend unit examples in about 29 s; 92 request specs in about 15 s; 76 frontend tests in seconds |

### 2.4 Known limits

- **Very large exports:** the register is built in memory. Beyond about 20,000 rows it should switch to streaming;
  that switch is designed but not built.
- **Audit log growth:** it is one table. At high volume it should be partitioned by month, also designed but not
  built.
- **Shared database:** Solid Queue uses the application database, so heavy job traffic competes with the web
  requests. At larger scale, jobs move to their own database or to Redis.
- **Measured on one machine:** the benchmark runs jobs inline in a single process. It shows query and calculation
  cost, not behaviour under several workers.
