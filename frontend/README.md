# Salary Assessment: Frontend (React SPA)

React + TypeScript + Vite single-page app. Runs on port 5173 and proxies `/api` to the Rails API.

- Architecture: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Tasks: [docs/TASKS.md](docs/TASKS.md)
- System design: [../docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md)

```bash
pnpm install
pnpm dev                # http://localhost:5173 (needs the API on :3000; ../bin/dev starts both)
pnpm test               # Vitest
pnpm check              # quality gate: oxlint, tsc, vitest, build
```

Set `API_PROXY_TARGET` if the API isn't on `http://localhost:3000`.
