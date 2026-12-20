# Salary Assessment: Backend (Rails API)

JSON API for HR, compensation and India payroll (PF, ESI, PT, TDS, monthly runs, Excel/PDF exports). Serves `/api/v1` on port 3000.

- Architecture: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Tasks: [docs/TASKS.md](docs/TASKS.md)
- System design: [../docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md)

```bash
bin/setup               # gems into vendor/bundle, create/migrate/seed the database
bin/rails server        # http://localhost:3000   (../bin/dev runs the worker and SPA too)
bin/jobs                # Solid Queue worker: payroll computation, exports, daily purge
bundle exec rspec       # tests
bin/ci                  # quality gate: rspec, rubocop, bundler-audit, brakeman
bin/rails db:seed       # re-apply the permission matrix + demo data (idempotent; SEED_PAYROLL_HISTORY=0 skips runs)
bin/rails "import:legacy[file.xlsx]" COMMIT=1 ACTOR=hradmin@example.com   # one-time import (dry run without COMMIT)
RAILS_ENV=test bin/rails perf:payroll N=10000                            # benchmark
```

Requires Ruby (see `../../.mise.toml`) and PostgreSQL reachable over its local socket (or set `DB_HOST`,
`DB_USERNAME`, `DB_PASSWORD`).
