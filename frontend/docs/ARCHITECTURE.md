# Frontend Architecture (React SPA)

The frontend's internals. The system design is in [../../docs/ARCHITECTURE.md](../../docs/ARCHITECTURE.md) and the
API is described in [../../backend/docs/ARCHITECTURE.md](../../backend/docs/ARCHITECTURE.md).
Work items: [TASKS.md](TASKS.md).

## Stack

React 19 · TypeScript · Vite · React Router · **MUI 9 (Material UI) + Emotion** · Public Sans (bundled, works
offline) · Vitest + Testing Library · oxlint. pnpm (version pinned in `../../.mise.toml`).

## Running

```bash
pnpm install
pnpm dev          # http://localhost:5173; /api is proxied to the Rails API
pnpm check        # lint + typecheck + tests + production build (local quality gate)
```

From the repository root, `bin/dev` starts the API and the SPA together.

| Env var (dev server) | Purpose | Default |
|---|---|---|
| `API_PROXY_TARGET` | Where Vite forwards `/api/*` | `http://localhost:3000` (Docker: `http://backend:3000`) |

### How it connects to the backend

```
Browser ── http://localhost:5173/api/v1/... ──▶ Vite dev proxy ──▶ Rails :3000/api/v1/...
```

The browser only ever talks to the SPA's own origin, so CORS doesn't come into play in development. The API's
`CORS_ORIGINS` setting covers direct calls. All requests go through `src/api/client.ts`, which relies on the httpOnly session cookie (same origin through the
Vite proxy), adds the `X-Requested-With` header, and handles 401 (go to login) and 403 (go to the Access Denied page).

## Design system (Minimals style)

The UI follows the look of the Minimals dashboard (minimals.cc) through **our own MUI theme**. The tokens were
measured from the public demo and re-implemented; no Minimals template code is used, so no licence applies.

| Token | Value |
|---|---|
| Font | Public Sans Variable |
| Primary | `#00A76F` (lighter `#C8FAD6`, light `#5BE49B`, dark `#007867`, darker `#004B50`) |
| Secondary / info / success / warning / error | `#8E33FF` / `#00B8D9` / `#22C55E` / `#FFAB00` / `#FF5630` |
| Text | `#1C252E` primary, `#637381` secondary, `#919EAB` disabled |
| Neutral background | `#F4F6F8` (table heads, page tints) |
| Radius | 8px controls, 16px cards and dialogs |
| Card shadow | `0 0 2px 0 rgba(145,158,171,.2), 0 12px 24px -4px rgba(145,158,171,.12)` |

- `src/theme/tokens.ts` holds the palette and grey scale. `src/theme/theme.ts` holds typography, shadows
  (`theme.customShadows.card|dropdown|dialog`) and component overrides. `AppThemeProvider` wraps the app and the tests.
- **Primary actions** use `variant="contained" color="inherit"`, the dark Minimals-style button. Secondary actions use
  `variant="outlined" color="inherit"`. Destructive actions use `color="error"`.
- **Status** uses `<Label color="success|warning|error|info|primary">`, a soft-tinted pill. It isn't a `Chip`.
- **Layout:** a 280px light sidebar with overline section headers and a pale-green active pill; a sticky blurred top
  bar with the scope label and account menu. Below the `lg` breakpoint the sidebar becomes a drawer.
- **Pages:** `PageHeader` (title, subtitle, actions), then content in `Card`s. Tables sit inside cards and use dashed
  row dividers.
- Use theme tokens (`sx`, `theme.palette.*`). No hex colours or stylesheets in pages.

## Structure

```
src/
  api/client.ts           fetch wrapper: cookie session, CSRF header, JSON, ApiError, 401/403 handlers, downloads/uploads
  auth/
    AuthContext.ts        useAuth(), permissionHelpers()
    AuthProvider.tsx      loads GET /me → user, roles, permissions, scopes
    RequirePermission.tsx route guard: login redirect / 403 redirect
  components/
    Can.tsx               hide actions the user lacks permission for
    Layout.tsx, Sidebar.tsx, Logo.tsx   dashboard shell
    Label.tsx, PageHeader.tsx, ErrorBanner.tsx, ConfirmDialog.tsx, ErrorBoundary.tsx
    StatementView.tsx     salary breakdown table + income-tax working
    DownloadButton.tsx, ExportButton.tsx   synchronous / background file downloads
  hooks/                  useApi (loading / error / reload), usePolling, useJobPolling
  theme/                  tokens, MUI theme, AppThemeProvider, type augmentation
  utils/                  format (money en-IN, dates, initials), errors
  navigation/navConfig.ts single list of nav items and the permissions each one needs (sidebar + routes);
                          navTree() groups them into expandable sidebar menus (NAV_GROUPS)
  pages/                  one component per route (lazy-loaded in App.tsx)
    employee/             employee detail tabs
    payroll/              runs list, run detail, summary, entries, inputs, reconcile
    settings/             salary components, structures + editor, statutory rule sets
  types.ts                API types, including the Permission union (keep in sync with AccessControl::Matrix)
  test/                   fixtures (role users), renderWithAuth helper, setup
```

## Rules

1. **The server is the security boundary.** Guards and `<Can>` only shape the UI; never rely on them to protect
   data.
2. **Permissions come from `GET /me`,** never from anything stored in the browser. Use `can()` / `canAny()` from `useAuth()`.
3. **One source for navigation:** add a route by adding a `NAV_ITEMS` entry (path + `anyOf`) and wrapping the route
   in `guard(path, …)` in `App.tsx`.
4. **Money arrives as strings** (decimal). Format with `formatMoney`; payroll uses `en-IN` / ₹ (lakh grouping).
   Never do arithmetic on money in the browser; totals come from the API.
5. **Large lists are paginated on the server** (5,000+ employees). No loading everything client-side.
6. **Long-running work** (payroll compute, bulk exports) is async: request it, poll its status, then download.
7. **Accessibility:** label every input, use real `<button>`s, and make sure every action works with the keyboard.
8. **Reuse before you copy:** server-paged tables use `useServerPagination`; a work-state picker is `<StateSelect>`;
   reference lists the backend owns (such as Indian states) are loaded from `/reference/*`, never copied into `src/`.

**Duplication review (Phase 7, 2026-12-20).** A scan for blocks of ≥ 10 lines that match once identifiers, strings,
numbers and imports are normalised finds only declarations: the route list in `App.tsx`, the type definitions, and
the form-state setup each dialog needs (`form`/`error`/`fields`). They are left as they are on purpose.

## Pages

| Route | Needs |
|---|---|
| `/login`, `/403` | – |
| `/` Dashboard | `employees.read` (otherwise redirects to the first permitted page). Cards in `pages/dashboard/`: pay run with next step (start next month / compute / review & approve), to-do list from the API, statutory dues per month (EPF, ESI, PT, TDS), employee summary, payroll cost chart for the FY (MUI X Charts, with a table view), headcount by department/country. All figures come from `GET /dashboard` (`DashboardOverview`), scoped by the API |
| `/employees` | `employees.read`; server-paginated DataGrid; CTC column and bulk breakdown exports need `salaries.read` |
| `/employees/:id?tab=` | Overview, Statutory (PAN/bank masked without `employees.pii.read`), Compensation and Salary breakdown (`salaries.*`), Tax declarations (`tax_declarations.*`) |
| `/payroll`, `/payroll/:id` | `payroll.read`; actions follow the run's `can` block (compute, approve, delete, inputs, reconcile) |
| `/exports` | `salaries.read` or `payroll.read`; only your own files |
| `/salary-components`, `/salary-structures(/new, /:id)`, `/statutory(/:id)` | `salary_components.manage`, `salary_structures.manage`, `statutory_settings.manage` |
| `/import` | `employees.create` (the API also needs `salaries.create` and org-wide) |
| `/departments`, `/designations` | `*.manage` |
| `/users`, `/roles`, `/audit-logs` | `users.manage`, `roles.manage`, `audit_logs.read` |

## Sessions, files and jobs

- **Auth:** the API sets an httpOnly session cookie. `api/client.ts` sends `credentials: 'same-origin'` and
  `X-Requested-With: XMLHttpRequest` on every request and never stores a token. `AuthProvider` asks `GET /me` on
  start-up; a 401 mid-session sends the user to the login page with a "session ended" notice.
- **Downloads:** `api.download(path, fallbackName)` saves a generated file under the server's filename.
  `<DownloadButton>` handles synchronous files (breakdown .xlsx/.pdf, payslip, CSV, import template).
- **Background exports:** `<ExportButton kind params>` uses `useJobPolling`: `POST /exports`, then poll
  `GET /exports/:id` until it completes, then download. An expired file (410) shows "generate it again".
- **Polling:** `usePolling(fn, active, ms)` (also used for the payroll compute progress).
- **Money:** `utils/format.ts`: `formatMoney` (₹, `en-IN` lakh grouping), `formatAmount` (no symbol, for tables),
  `formatLakh`, dates without timezone drift, `financialYear` / `shiftFinancialYear`.
- **Errors:** every page is wrapped in an `ErrorBoundary` (keyed by path), so one page crashing can't blank the app.

## Testing

Unit and component tests sit next to the code (`*.test.tsx`) and are rendered with `renderWithAuth(ui, user)`
using the role fixtures in `src/test/fixtures.ts`. Every new page needs tests showing that:

- it hides actions the role lacks;
- its route redirects to 403 without the permission;
- it shows API errors.
