# How this was built with AI tools

This document explains how the solution was built with an AI coding agent: the tools, the working method, the
prompts given, what the human decided and what the AI did, how the AI's output was checked, and where it went
wrong. Requirements: [REQUIREMENTS.md](REQUIREMENTS.md). Trade-offs: [TRADEOFFS_AND_PERFORMANCE.md](TRADEOFFS_AND_PERFORMANCE.md).

## 1. Tools

| Tool | Used for |
|---|---|
| **Claude Code** (Anthropic's agentic coding CLI) with **Claude Opus** | Planning, asking clarifying questions, writing code, tests and docs, running commands, git |
| **Sub-agents** in Claude Code | Parallel work on independent parts, such as writing unit specs for six areas at once in Phase 6, each against its own test database |
| **agent-browser** (a browser-automation skill) | Signing in as each demo user and checking the real UI: menus, buttons, dropdowns, the 403 page |
| **Claude artifacts** | A 44-second product-tour video of the app, made with an animation artifact and exported as [docs/media/product-tour.gif](media/product-tour.gif) |
| `bin/check`, RSpec, Vitest, RuboCop, Brakeman, SimpleCov | The checks every AI change had to pass |

## 2. Working method

The same loop was used for every phase:

```mermaid
flowchart LR
  A["Request<br/>(human)"] --> B["Clarifying questions<br/>with a recommended option"]
  B --> C["Answers<br/>(human)"]
  C --> D["Docs first: architecture,<br/>roadmap, tasks with<br/>acceptance criteria"]
  D --> E["Approval<br/>(human)"]
  E --> F["Build one task:<br/>code + tests"]
  F --> G["Verify: bin/check,<br/>coverage gate,<br/>browser check"]
  G --> H["Commit and push<br/>one task"]
  H --> F
  G -. "feedback<br/>(human)" .-> F
```

Two standing instructions were saved in the agent's memory so they applied in every session:

1. **Plan before building.** For any larger feature, ask the architecture and domain questions first, write the
   architecture, roadmap and tasks in `docs/`, and only then write code, task by task. This came from the human's
   reaction to the first version (see prompt 3 below): it had been built straight from the brief, on assumptions
   nobody had checked.
2. **One commit per task.** Commit and push each task or fix separately, after its checks pass, so the history
   shows how the work developed.

## 3. Who decided what

| The human decided | The AI did |
|---|---|
| The problem and every requirement | Turned requirements into questions with options, and recommended one |
| Every answer to those questions (stack, India-only payroll, single approval by Finance, one-time import, 5,000+ employees, no self-service) | Wrote the architecture, roadmap and task lists from those answers |
| Approval of each phase plan before it was built | Built each task: code, tests, migrations, docs |
| The look (a Minimals-style theme) and the product feedback: the missing payroll buttons, a better dashboard, an expandable sidebar | Investigated each report, fixed it and checked it in the browser |
| The testing standard: pure unit tests by layer, 100% line coverage, at least 90% branch coverage | Wrote 1,062 unit examples to reach 100% of lines and branches, and the guard enforcing "no database" |
| Asking for a DRY review, and approving the refactor | Found the duplication, planned Phase 7, refactored without changing behaviour |
| Asking for the full-platform architecture, and that skipped modules be explained by the time available | Wrote [PLATFORM_ARCHITECTURE.md](PLATFORM_ARCHITECTURE.md) |
| What goes into git and when | Split the work into commits, wrote the messages, pushed |

## 4. The prompts

These are the human's prompts, in order and verbatim (spelling as typed). Answers to the AI's multiple-choice
questions are summarised in [REQUIREMENTS.md](REQUIREMENTS.md) §4 rather than repeated here.

### Build the access-control system

1. *(The access-control brief, pasted in full; reproduced in [REQUIREMENTS.md](REQUIREMENTS.md) §2.)*
2. "Did we create docker compose?" → "yes"

### Plan the real problem

3. "There are lot of things are missing and lets start from planning. In the planning phase lets create overall
   system architecture, plans and tasks. Ask questions on system architecture and clarify what we need. Finally I
   need to export the salary breakdown of employees as excel/pdf format. Right now they are processing and
   managing in excel. So salary management should be automated."
4. "Create docs and tasks in front end folder as well as backend folder. No need to create git repository. It just
   a local application. Make sure both frontend and backend properly wired to execute this salary management
   application."

### Build the phases

5. "start phase 1. Use minimals theme for front end design. Check this https://minimals.cc/dashboard and let me
   know"
6. "Great. Let complete other phases"

### Product feedback

7. "I logged in as hradmin@example.com. I didnt see any buttons to generate payroll"
8. "See the dashboard in the picture and improve the dashboard more", followed by a link to Zoho Payroll India's
   product page as the reference: "see this link"
9. "I think left side menu can be converted to expandable where side menus can appear inside main menu"
10. "Can you create a video of our application?" → "I am going to give this for my interview selection." Result:
    [docs/media/product-tour.gif](media/product-tour.gif)

### Version control

11. "Lets create a git repo and push at different commits." (then the repository URL)
12. "before that commit and push" · "Create a commit and push" · "git status"

### Test quality

13. "Do we have unit test coverage 100% for api?"
14. "Let's improve the spec coverage. The spec should be a pure unit tests."

### Code quality

15. "Check whether the application has built in DRY principle?" → "Yes" (write up a plan) → "Yes" (approve it)
16. "who will be approving the compensation for employee?"

### Architecture and submission

17. *(A brief asking for a complete end-to-end platform architecture: employer and employee onboarding,
    self-service, payroll configuration, payslips, tax, email and in-app notifications, multi-country payroll and
    payments; existing modules to be kept, new ones marked; no implementation plans.)* Result:
    [PLATFORM_ARCHITECTURE.md](PLATFORM_ARCHITECTURE.md).
18. "Also provide the reason why it was skipped. It was skipped due to the period of time we have"
19. *(The assessment's "Development Approach" and "Artifacts" brief)* "Are we meeting this expectation" → "Yes"
    (add the missing artifacts: this document, [REQUIREMENTS.md](REQUIREMENTS.md) and
    [TRADEOFFS_AND_PERFORMANCE.md](TRADEOFFS_AND_PERFORMANCE.md))

## 5. How the AI's output was checked

Nothing was taken on trust. Each change had to pass checks that don't depend on the AI's own claims:

- **One quality gate:** `bin/check` runs the backend (unit suite with a coverage gate, request specs, RuboCop,
  bundler-audit, Brakeman) and the frontend (oxlint, TypeScript, Vitest, production build).
- **Coverage gate on the unit suite alone:** 100% of lines and branches (2,853 lines, 731 branches). Request specs
  don't count towards it, so every branch has a unit test of its own.
- **"No database" guard:** specs for the domain, policies, serializers, controllers and jobs fail if they run SQL.
  When first switched on it caught 38 policy specs that were still creating database records; they were rewritten.
- **Request specs** check the real stack for every access rule in the brief: 401, 403, 404 for out-of-scope records,
  department and country limits, read-only Finance and Auditor, organisation-wide Super Admin.
- **Browser checks:** after UI changes the agent signed in as the relevant demo user and checked the actual screen.
  That's how the fix for the hidden payroll section (prompt 7) was verified.
- **Benchmark:** the 5,000-employee target was measured, not assumed (10,008 employees in 15.2 s).

### Bugs the tests found

Writing the unit tests in Phase 6 turned up real defects. Each was fixed in its own commit, with a test proving it:

| Commit | Bug |
|---|---|
| `28f661d` | An unknown export type or a malformed financial year returned 500 instead of 400 |
| `a8c2216` | A refused export job failed with an unreadable error |
| `7adfcf3` | Professional tax could show as 2499.999… instead of 2500 |
| `3e94e65` | An import row naming no salary structure gave a confusing error when several were active |
| `868cb78` | The payroll summary crashed when an employee's previous net pay was zero |
| `7336c63` | Bulk salary breakdowns weren't in employee-code order |
| `82cd62c` | A user could be given the same department or country scope twice; now prevented in the model and by a unique index |

## 6. Where the AI went wrong, and how it was caught

| What happened | How it was caught | Fix |
|---|---|---|
| The first build followed the brief literally and missed the real problem (payroll and exports) | The human: "There are lot of things are missing and lets start from planning" | A planning phase with questions, then the plan-before-build rule for every later phase |
| The Docker copy of the app never re-ran the seed after upgrades, so HR Admin had no payroll permissions and the payroll section was hidden | The human, signed in as HR Admin (prompt 7) | Docker start-up now re-seeds an older database, and the worker waits for the backend; checked in the browser |
| While splitting the work into commits, test files landed in the wrong commit | Reviewing the commits before pushing | Commits redone before the first push |
| Regenerating `structure.sql` reformatted unrelated constraints | Reviewing the diff | Kept only the real change |
| After the new migration, the Docker copy of the app returned 500 errors | Checking the running app, not only the tests | Docker images rebuilt and the migration applied |
| A diagram in the platform architecture had a syntax error that stopped it rendering | Rendering every diagram in a browser before committing | Fixed; all diagrams render |
| Two tests compared against today's date and could fail if a run crossed midnight | Reviewing the tests against the "deterministic" requirement | Both now fix the clock |

## 7. About the commit history

The first instruction was "No need to create git repository. It just a local application" (prompt 4), so phases
0–5 were built before any repository existed. When a repository was requested (prompt 11), that work was split
into 14 logical commits in build order: docs, backend skeleton, data model, access control, payroll engine, API,
tests, then the frontend in the same way. Those commits all carry the same timestamp because they were created
together. Their order shows the structure of the work, not its timing.

**Everything after that** (Phase 6 tests, the bug fixes, Phase 7 refactoring, the architecture and these documents)
was committed and pushed one task at a time, as it was done.
