# Platform Architecture: the complete payroll product

Status: **Target blueprint** (2026-12-20). This document describes the whole platform: employer onboarding,
employee onboarding and self-service, payroll in several countries, tax, payslips, notifications and salary
payments. It shows what exists today, what exists in part, and what is missing, and how all of it fits together.

It **extends** [ARCHITECTURE.md](ARCHITECTURE.md), which remains the record of the system as built (decisions D1–D12,
the payroll engine, the data model). Nothing here removes or redesigns existing functionality: every existing module
keeps its place and responsibilities, and the new ones are added around it. Access control is detailed in
[ACCESS_CONTROL.md](ACCESS_CONTROL.md). App internals: [backend](../backend/docs/ARCHITECTURE.md),
[frontend](../frontend/docs/ARCHITECTURE.md).

**Legend used throughout**

| Mark | Meaning |
|---|---|
| ✅ **Existing** | Built, tested and in use today |
| ◐ **Partial** | The core exists; the capabilities listed as missing do not |
| ➕ **New** | Not built; proposed by this blueprint |

In diagrams: solid green boxes are existing, amber boxes are partial, and dashed blue boxes are new.

---

## 1. Scope and the end-to-end lifecycle

The product serves three kinds of organisation and person:

- **Employers** (tenants): companies that sign up, are verified, configure their organisation, and run payroll.
- **Employer staff**: HR, Finance, managers and auditors, working inside one employer. These are the only users today.
- **Employees**: people paid by an employer, who will sign in to their own self-service portal.

A fourth party, the **platform operator** (the company running the product), verifies employers, manages
subscriptions and supports customers.

```mermaid
flowchart LR
  A["1 Employer signs up<br/>and is verified"] --> B["2 Organisation set up:<br/>entities, countries, policies,<br/>pay calendars, bank accounts"]
  B --> C["3 Employees onboarded:<br/>invite, details, documents,<br/>agreement e-signed"]
  C --> D["4 Payroll configured:<br/>structures, compensation,<br/>country rules, tax details"]
  D --> E["5 Monthly payroll:<br/>attendance and inputs,<br/>compute, review, approve, lock"]
  E --> F["6 Payslips published<br/>and tax computed"]
  F --> G["7 Salaries paid<br/>through bank or<br/>payment provider"]
  G --> H["8 Payments reconciled,<br/>accounts posted,<br/>statutory filings made"]
  H --> I["9 Year end: tax forms<br/>issued to employees"]
  E -. "notifications at every step" .-> N(("Email and<br/>in-app"))
  F -.-> N
  G -.-> N
  C -.-> N

  classDef existing fill:#C8FAD6,stroke:#007867,color:#1C252E
  classDef partial fill:#FFF5CC,stroke:#B76E00,color:#1C252E
  classDef new fill:#E3F2FD,stroke:#006C9C,stroke-dasharray:5 4,color:#1C252E
  class E existing
  class C,D,F,I partial
  class A,B,G,H,N new
```

Today the product covers step 5 fully and parts of 3, 4, 6 and 9, for **one company** and **India payroll**. The
other steps were left out because of the time available for this build; §3 explains the choice.

---

## 2. High-level system architecture

```mermaid
flowchart TB
  subgraph Clients["Client applications"]
    direction TB
    EAC["Employer Admin Console<br/>React SPA, today's app"]
    ESS["Employee Self-Service<br/>Portal"]
    OPS["Platform Operator<br/>Console"]
    SIGNUP["Public sign-up<br/>site"]
  end

  subgraph Edge["Edge"]
    direction TB
    GW["API gateway / reverse proxy<br/>TLS, WAF, rate limits"]
    RT["Real-time channel<br/>WebSockets"]
  end

  subgraph Domain["Business modules (core API, modular monolith)"]
    direction TB
    subgraph DataIO["Data in and out"]
      direction LR
      REPORTS["Reports and exports"]
      IMPORT["Data import"]
    end
    subgraph Money["Money and compliance"]
      direction LR
      PAY["Payments and<br/>disbursement"]
      RECON["Reconciliation and<br/>accounting export"]
      FILINGS["Statutory filings"]
    end
    subgraph Payroll["Payroll and tax"]
      direction LR
      COMP["Compensation and<br/>payroll configuration"]
      CPACK["Country packs<br/>rules, forms, calendars"]
      ENGINE["Payroll engine<br/>pure calculation"]
      RUNS["Payroll runs"]
      PAYSLIP["Payslips"]
      TAX["Tax management<br/>declarations, proofs, forms"]
    end
    subgraph People["People and organisation"]
      direction LR
      EMPONB["Employer onboarding<br/>and subscription"]
      ORG["Organisation<br/>departments, designations,<br/>entities, locations"]
      PEOPLE["Employee records"]
      EONB["Employee onboarding"]
      LEAVE["Leave and attendance"]
    end
  end

  subgraph Platform["Shared platform services"]
    direction TB
    subgraph Flow["Messaging and processing"]
      direction LR
      EVT["Event bus<br/>transactional outbox"]
      JOBS["Jobs and scheduler"]
      WF["Workflow and approvals"]
      NOTIFY["Notification hub<br/>email, in-app, SMS"]
      DOCS["Document service<br/>storage, e-sign, scanning"]
      INTEG["Integration hub<br/>public API, webhooks"]
    end
    subgraph Trust["Identity, access and governance"]
      direction LR
      IAM["Identity and sessions"]
      AUTHZ["Authorization<br/>RBAC, scopes, policies"]
      TEN["Tenant management"]
      AUDIT["Audit log"]
      CONF["Configuration and<br/>feature flags"]
      REF["Reference data"]
    end
  end

  subgraph Data["Data stores"]
    direction TB
    PG[("PostgreSQL<br/>tenant rows")]
    PAYDB[("Payments schema")]
    OBJ[("Object storage")]
    CACHE[("Cache")]
    DW[("Analytics store")]
  end

  subgraph External["External systems"]
    direction TB
    subgraph ExtTrust["Verification and government"]
      direction LR
      KYB["Business and identity<br/>verification"]
      ESIGN["E-signature"]
      IDP["Customer SSO<br/>identity providers"]
      GOV["Government portals"]
    end
    subgraph ExtComms["Communication"]
      direction LR
      EMAILP["Email provider"]
      SMSP["SMS / push"]
    end
    subgraph ExtMoney["Money"]
      direction LR
      BANKS["Banks and<br/>payout providers"]
      FX["Exchange-rate feed"]
      BILL["Subscription billing"]
      ACCT["Accounting systems"]
    end
  end

  Clients -- "HTTPS / JSON" --> Edge
  Edge -- "REST, WebSockets" --> Domain
  Domain -- "calls, events" --> Platform
  Domain --> Data
  Platform --> Data
  Money -- "payment APIs, bank files,<br/>status webhooks" --> ExtMoney
  Platform -- "delivery, webhooks" --> ExtComms
  Platform -- "verification, e-sign, SSO,<br/>statutory returns" --> ExtTrust

  classDef existing fill:#C8FAD6,stroke:#007867,color:#1C252E
  classDef partial fill:#FFF5CC,stroke:#B76E00,color:#1C252E
  classDef new fill:#E3F2FD,stroke:#006C9C,stroke-dasharray:5 4,color:#1C252E
  class EAC,AUTHZ,AUDIT,ORG,PEOPLE,ENGINE,RUNS,REPORTS,IMPORT,PG existing
  class IAM,REF,JOBS,DOCS,COMP,CPACK,PAYSLIP,TAX,EONB,OBJ partial
  class ESS,OPS,SIGNUP,GW,RT,TEN,CONF,WF,NOTIFY,EVT,INTEG,EMPONB,LEAVE,PAY,RECON,FILINGS,CACHE,DW,PAYDB new
  class BANKS,EMAILP,SMSP,KYB,ESIGN,GOV,FX,IDP,BILL,ACCT new
```

The links in this diagram join **layers**, not single boxes. Which module talks to which, and how, is in §5 and §6;
which module uses which external system is in §11.

### 2.1 Deployable units

The platform stays a **modular monolith** at its core: one Rails API with clearly bounded modules, sharing one
PostgreSQL database with per-module table ownership. That keeps transactions simple where payroll needs them (a run's
approval and lock are one database transaction today). Three areas have reasons to run as **separate services**: they
talk to the outside world, scale differently, or need stronger isolation.

| Unit | Status | Runs | Why separate |
|---|---|---|---|
| Employer Admin Console | ✅ (today's SPA) | React 19 + Vite | – |
| Employee Self-Service Portal | ➕ | React, mobile-first, installable (PWA) | Different users, navigation and security posture; shares the design system and API client |
| Platform Operator Console | ➕ | React | Operator-only; never deployed to the customer-facing domain |
| Public sign-up site | ➕ | Static site | Unauthenticated traffic kept away from the app |
| API gateway / reverse proxy | ➕ | TLS termination, WAF, rate limits, routing to the API and real-time nodes | Today the Vite dev proxy forwards `/api`; production needs a real edge |
| Core API (modular monolith) | ✅ | Rails 8.1 + Puma | – |
| Workers | ✅ | Same image, Solid Queue | Scale with payroll volume, not web traffic |
| Real-time gateway | ➕ | WebSockets (Action Cable / Solid Cable) | Long-lived connections |
| Notification service | ➕ | Worker pool + provider adapters | Bursty (payday), provider retries and rate limits |
| Payments service | ➕ | Isolated service and database schema | Moves money: strictest access, separate keys and credentials, own audit trail |
| Document service | ➕ | Object storage + scanning + e-sign adapters | Large files, malware scanning, retention rules |

---

## 3. Module catalogue: existing, partial and new

### Why the partial and new modules were not built

**They were left out because of the time available for this build, not because the design rejects them.** With a
fixed period, the build went deep on the part of the product everything else depends on: one company's
India payroll, correct and auditable from start to finish, with the security model and tests behind it. That meant
access control, employee records, compensation, the statutory engine, monthly runs, approval and lock, and the
exports HR uses today in Excel.

Building the core first was deliberate, because every other module hands off to it: payslips, payments, filings and
tax forms all start from an approved, locked payroll run. Building them first would mean building on a payroll
whose numbers weren't yet proven.

The planning decisions in [ARCHITECTURE.md](ARCHITECTURE.md) (§1) record where scope was drawn, and each one leaves
room for the module it postponed:

| Postponed for time | Planning decision | What was done so it can be added later |
|---|---|---|
| Employer onboarding, tenants, billing | D11: single company | Organisation, roles and scopes are kept separate, so a tenant boundary can wrap around them (§9) |
| Employee self-service and employee-entered data | D8: HR enters data for employees | Every rule sits in policies and services, not in screens, so a second client can reuse them under an "employee self" scope |
| Leave and attendance | D2: no attendance module | Loss-of-pay days already come in as payroll inputs; an attendance module would fill them instead of HR |
| Multi-country payroll | D3: India only, extensible | The engine is organised by country, with rules as data per year; India is the first country pack (§8) |
| Payslip publishing and archive | D10: payslips later | A payslip PDF can already be generated for each payroll entry |
| Tax forms (Form 16, proofs, returns) | D4: proofs and Form 16 later | Declarations, both regimes and year-to-date tax are already stored per financial year |
| Email and in-app notifications | Not in the first scope | Every important action is already recorded by the audit logger, the natural place to raise events from |
| Payments and banking | Not in the first scope | Bank details are stored encrypted, and net pay is fixed per employee once a run is locked |

### 3.1 The ten modules in scope

| # | Module | Status | What exists today | What is missing |
|---|---|---|---|---|
| 1 | **Employer onboarding** | ➕ New | One company, created by seeds; no sign-up | Registration, organisation profile, business verification (KYB) and operator approval, company settings, subscription plan and billing, tenant provisioning |
| 2 | **Employee onboarding** | ◐ Partial | HR creates employees one at a time or by one-time .xlsx import, with statutory fields validated (PAN, UAN, IFSC, ESI) and PII encrypted | Invitation and account activation, onboarding checklist, employee-entered personal and bank details, document collection and verification, offer letter and employment agreement with digital acceptance |
| 3 | **Employee self-service (ESS) portal** | ➕ New | None: employees have no login (decision D8) | Profile and personal-detail updates (with HR approval for sensitive fields), leave and attendance, documents, payslips, tax declarations and proofs, tax forms, payroll history, notification inbox |
| 4 | **Employee payroll configuration** | ◐ Partial, mostly built | Salary component master; versioned salary structures (percent of CTC, percent of component, fixed, balancing); compensation (CTC) with maker-checker approval and arrears; India rule sets per FY; per-employee statutory settings (work state, PF opt-out, tax regime) | Country packs beyond India; pay groups and pay frequencies (monthly only today); employee-level recurring items (loans, advances, recurring deductions); reimbursements; variable pay and bonus plans |
| 5 | **Payslip management** | ◐ Partial | A payslip PDF per payroll entry, downloadable by permitted staff; salary breakdown in .xlsx and .pdf | Automatic generation and publishing when a run is approved; a payslip archive; employee access via ESS; email distribution with optional PDF password; regeneration rules after corrections (shown as arrears next month) |
| 6 | **Tax management and forms** | ◐ Partial | India TDS under old and new regimes, projected over the year; tax declarations entered by HR; annual tax statement; rule sets versioned by financial year | Employee-submitted declarations and proofs, a proof verification workflow, India Form 12BB, Form 16 and quarterly TDS return data (24Q); tax forms for other countries (for example W-4 and W-2 in the US); a tax-document archive |
| 7 | **Email notification service** | ➕ New | Rails mailer scaffolding only; nothing is sent | Templates per event and locale, provider adapters, delivery tracking (sent, delivered, bounced), suppression lists, attachment policy (no salary data in plain email bodies) |
| 8 | **Application notification service** | ➕ New | None | In-app inbox, real-time push to open sessions, per-user preferences by category and channel, read/unread status, history and retention |
| 9 | **Multi-country payroll** | ◐ Partial | Country codes on employees, structures, rule sets and access scopes; compensation in any ISO currency; the engine is organised by country, with India built; non-India employees are kept as HR records without payroll (D3) | Country packs for other jurisdictions; legal entities per country; currencies and exchange rates; local payment methods and bank formats; country pay calendars, holidays and workflows |
| 10 | **Payments and banking** | ➕ New | Employee bank account (encrypted) and IFSC; net pay per employee in an approved, locked run | Payment batches from approved runs, approval before release, bank and payout-provider integrations, status tracking, failure handling and retries, reconciliation against bank statements, transaction history and audit |

### 3.2 Modules and shared services that already exist

These stay as they are; new modules build on them.

| Module | Status | Role in the full platform |
|---|---|---|
| Authorization (RBAC, designation-independent roles, department and country scopes, default-deny policies) | ✅ | Becomes tenant-aware; ESS adds an "employee self" scope (an employee sees only their own records) |
| Identity and sessions (httpOnly cookie sessions, revocation, rate limits) | ◐ | Exists for employer staff; extends to employee accounts, MFA and SSO |
| Audit log (allowed and denied actions, before/after metadata) | ✅ | Platform-wide, including operator actions and every payment state change |
| Organisation structure (departments, designations) | ✅ | Extended with legal entities, locations and cost centres |
| Employee records (statutory master, PII encrypted and masked) | ✅ | The system of record that onboarding writes into and ESS reads from |
| Compensation and salary structures | ✅ | Unchanged; becomes part of module 4 |
| Statutory rule sets (versioned JSON per country and FY) | ✅ | The model every country pack follows |
| Payroll engine (pure, deterministic, traced) | ✅ | Unchanged contract; country packs plug into it |
| Payroll runs (batched compute, review, maker-checker approval, database lock) | ✅ | Emits the events that drive payslips, payments and notifications |
| Reports and exports (payroll register, breakdowns, reconciliation against Excel) | ✅ | Extended with filings, accounting and analytics outputs |
| Data import (validated .xlsx, dry run then commit) | ✅ | Reused by employer onboarding for bulk employee loads |
| Dashboard | ✅ | Tenant-aware; an ESS home page is added |
| Background jobs (Solid Queue worker) | ✅ | Gains a scheduler and an event dispatcher |
| File storage (Active Storage, expiring signed downloads) | ◐ | Local disk today; object storage with retention classes in the target |
| Reference data (`/reference/indian_states`) | ◐ | Grows into countries, currencies, holidays and banks |

### 3.3 Additional modules this blueprint identifies as missing

The ten modules above depend on capabilities that were not in the list. Without them the end-to-end flow has gaps.

| Module | Status | Why the platform needs it |
|---|---|---|
| **Tenant management** | ➕ | Every record must belong to an employer; isolation, provisioning, suspension, data export and deletion per tenant |
| **Subscription and billing** | ➕ | Plans, seats (active employees), invoices; drives feature limits through configuration |
| **Platform operator console** | ➕ | Business verification queue, tenant support, plan changes; operator access is audited and time-limited |
| **Leave and attendance** | ➕ | ESS shows it, and it feeds loss-of-pay into payroll instead of HR typing LOP days (today's `payroll_inputs`) |
| **Workflow and approvals engine** | ➕ | Today each maker-checker flow is coded on its own (compensation, payroll run). Onboarding, profile changes, proofs, leave and payment release need configurable multi-step approvals |
| **Document management and e-signature** | ➕ | Onboarding documents, agreements, proofs, payslips and tax forms need one storage, scanning, retention and access model |
| **Statutory filings and compliance calendar** | ➕ | Payroll creates obligations: India PF ECR, ESI returns, PT returns, TDS challans and 24Q; US federal and state filings. A calendar tracks due dates per entity |
| **Accounting integration** | ➕ | Approved runs and settled payments become journal entries in the employer's accounting system |
| **Reimbursements and expenses** | ➕ | Claims with receipts, approval, tax treatment and payment with salary |
| **Loans and salary advances** | ➕ | Recurring recoveries through payroll deductions |
| **Off-boarding and full-and-final settlement** | ➕ | Leaver pay, leave encashment, gratuity, recoveries, final payslip and forms (open question 7 in ARCHITECTURE.md) |
| **Integration hub** | ➕ | A documented public API, outgoing webhooks for customer systems, and connectors to HR systems and identity providers |
| **Exchange-rate service** | ➕ | Daily rates with source and timestamp, frozen per payroll run for reporting in a base currency |
| **Data privacy and retention** | ➕ | Consent records, data-subject requests (access, correction, erasure where the law allows), retention per document class (payroll records are often kept for many years by law) |
| **Analytics and reporting store** | ➕ | Cross-period and cross-country reporting without loading the transactional database |
| **Observability and operations** | ◐ | Health checks and logs exist; add metrics, traces, alerting and a status page |
| **Secrets and key management** | ◐ | Rails credentials and Active Record Encryption keys today; a key-management service with rotation in the target, and separate keys per tenant for the most sensitive fields |

---

## 4. Shared platform components

| Component | Status | Responsibility | Used by |
|---|---|---|---|
| **Identity and sessions** | ◐ | Accounts for employer staff and employees; password, MFA (TOTP or passkeys), SSO through OIDC/SAML to the customer's identity provider; server-side sessions; device and session list; account recovery | Every client |
| **Authorization** | ✅ | Permission matrix, roles, department and country scopes, default-deny policies, and service-level re-checks (today). Adds: tenant boundary, an employee-self scope, operator roles with break-glass access | Every module |
| **Tenant management** | ➕ | Tenant lifecycle (pending verification → active → suspended → closed), tenant context on every request and job, per-tenant configuration and limits | Every module |
| **Audit log** | ✅ | Append-only record of allowed and denied actions with actor, tenant, request id and before/after values | Every module, operator console |
| **Configuration and feature flags** | ➕ | Tenant settings (pay day, cut-off, approval chains), plan features, country enablement, gradual rollout of new behaviour | Every module |
| **Reference data** | ◐ | Countries, states and provinces, currencies, banks and branch codes, public holidays per region | Organisation, people, country packs, payments |
| **Workflow and approvals** | ➕ | Declarative approval chains (who, in what order, with what thresholds), SLA reminders, delegation, separation of duties (maker ≠ checker, as today) | Onboarding, compensation, payroll, tax proofs, leave, payments |
| **Document service** | ◐ | Upload, malware scan, classify, store with retention class, generate (PDF), e-sign, signed and expiring downloads | Onboarding, ESS, payslips, tax, filings |
| **Notification hub** | ➕ | One entry point: event → recipients → preferences → channels (email, in-app, SMS, push) → delivery tracking | All modules |
| **Event bus** | ➕ | Domain events written in the same transaction as the change (outbox), then dispatched to subscribers; at-least-once delivery, idempotent consumers | All modules |
| **Jobs and scheduler** | ✅ jobs / ➕ scheduler | Background work (exists); recurring schedules per tenant and time zone, such as monthly run creation, reminders and filing due dates | Payroll, notifications, filings, retention |
| **Integration hub** | ➕ | Public REST API with tenant-scoped API keys and OAuth clients, outgoing signed webhooks, incoming webhooks from providers (verified, de-duplicated) | Customers' systems, providers |
| **Observability** | ◐ | Structured logs with tenant and request ids, metrics, traces, alerting | Operations |

---

## 5. Relationships and dependencies

### 5.1 Module dependency map

An arrow means "depends on" (calls, reads from, or reacts to events of).

```mermaid
flowchart LR
  EMPONB["Employer onboarding"] --> TEN["Tenant mgmt"]
  EMPONB --> BILLING["Subscription and billing"]
  ORG["Organisation"] --> TEN
  PEOPLE["Employee records"] --> ORG
  EONB["Employee onboarding"] --> PEOPLE
  EONB --> DOCS["Documents and e-sign"]
  EONB --> WF["Workflow"]
  ESS["ESS portal"] --> PEOPLE
  ESS --> LEAVE["Leave and attendance"]
  ESS --> PAYSLIP["Payslips"]
  ESS --> TAX["Tax management"]
  ESS --> DOCS
  COMP["Payroll configuration"] --> PEOPLE
  COMP --> CPACK["Country packs"]
  RUNS["Payroll runs"] --> COMP
  RUNS --> ENGINE["Payroll engine"]
  RUNS --> LEAVE
  RUNS --> TAX
  ENGINE --> CPACK
  TAX --> CPACK
  PAYSLIP --> RUNS
  PAY["Payments"] --> RUNS
  PAY --> PEOPLE
  PAY --> CPACK
  RECON["Reconciliation and accounting"] --> PAY
  RECON --> RUNS
  FILINGS["Statutory filings"] --> RUNS
  FILINGS --> TAX
  FILINGS --> PAY
  CPACK --> FXS["Exchange rates"]
  CPACK --> REF["Reference data"]

  classDef existing fill:#C8FAD6,stroke:#007867,color:#1C252E
  classDef partial fill:#FFF5CC,stroke:#B76E00,color:#1C252E
  classDef new fill:#E3F2FD,stroke:#006C9C,stroke-dasharray:5 4,color:#1C252E
  class ORG,PEOPLE,RUNS,ENGINE existing
  class EONB,COMP,CPACK,PAYSLIP,TAX,DOCS,REF partial
  class EMPONB,TEN,BILLING,WF,ESS,LEAVE,PAY,RECON,FILINGS,FXS new
```

Every module also depends on the platform services in §4 (identity, authorization, tenant context, audit,
configuration, events, notifications); those edges are left out to keep the map readable.

**Rules that keep the dependencies healthy**

1. **The payroll engine depends on nothing.** It stays a pure function of its context (today's principle). Country
   packs supply rules as data and calculators as code behind one interface; the engine never queries the database,
   calls a provider or reads the clock.
2. **Approved runs are the hand-off point.** Payslips, payments, filings and accounting read from an approved, locked
   run and its snapshot; they never recompute. A correction is a new item in a later run (arrears), as today.
3. **Payments never write payroll data.** They hold their own records (batches, instructions, transactions) that
   point to payroll entries by id. A failed payment does not reopen a run.
4. **Notifications are downstream only.** No module waits on an email or in-app message being delivered.
5. **ESS has no business logic of its own.** It is a client of the same modules, under the employee-self scope.

### 5.2 Dependency matrix (who calls whom synchronously)

| Caller ↓ / Callee → | People | Payroll config | Payroll runs | Tax | Payslips | Payments | Documents | Workflow |
|---|---|---|---|---|---|---|---|---|
| Employee onboarding | write | – | – | read (tax fields) | – | – | write | start |
| ESS portal | read / request change | read | – | read / submit | read | read status | read / upload | start |
| Payroll runs | read | read | – | read | – | – | – | start (approval) |
| Payslips | read | – | read | read | – | – | write (PDF) | – |
| Payments | read (bank) | – | read (net pay) | – | – | – | – | start (release) |
| Statutory filings | read | – | read | read | – | read | write (returns) | – |
| Reconciliation | – | – | read | – | – | read | – | – |

---

## 6. How the modules communicate

### 6.1 Mechanisms

| Mechanism | Used for | Notes |
|---|---|---|
| **REST/JSON over HTTPS** (`/api/v1`) | Clients to the core API; module-to-module calls inside the monolith go through service objects, not HTTP | Existing. Errors `{ error, details? }`; cookie session with `X-Requested-With` for browsers |
| **Public API** (`/api/public/v1`) | Customer systems (HRIS, ERP) | ➕ Tenant-scoped API keys or OAuth client credentials; versioned; rate-limited per tenant |
| **Domain events through a transactional outbox** | Reacting to business facts (run approved, employee activated) | ➕ The event row commits with the change; a dispatcher delivers it to subscribers through the job queue. Today's Solid Queue carries it; a message broker can replace the dispatcher when volume or the number of services grows, without changing producers |
| **Job queue** | Long or bulk work: computing payroll, generating payslips and files, sending notifications, payment polling | Existing (Solid Queue, separate worker). Queues per workload so payday notifications can't delay a payroll computation |
| **Scheduler** | Time-based work per tenant and time zone | ➕ Monthly run creation, reminders, filing due dates, exchange-rate fetch, retention purges |
| **WebSockets** | In-app notifications and live progress (run computation, payment batches) | ➕ Replaces today's polling for progress; polling stays as the fallback |
| **Outgoing webhooks** | Telling customer systems about events | ➕ Signed payloads, retries with back-off, delivery log per endpoint |
| **Incoming webhooks** | Payment status, email delivery, e-sign completion, verification results | ➕ Signature verified, stored, de-duplicated by provider event id, then processed asynchronously |
| **File exchange** | Banks and government portals that accept files rather than APIs | ➕ Generated files (bank payment files, statutory returns) through the document service; some portals need a person to upload them |

### 6.2 Domain event catalogue

| Event | Producer | Main consumers |
|---|---|---|
| `employer.registered` / `employer.verified` / `employer.suspended` | Employer onboarding | Tenant mgmt, billing, notifications, operator console |
| `subscription.changed` | Billing | Configuration (plan limits), notifications |
| `employee.invited` / `employee.onboarding_completed` / `employee.activated` | Employee onboarding | People, ESS (account), notifications, workflow |
| `employee.profile_change_requested` / `employee.profile_changed` | ESS / People | Workflow, payroll config (bank, state, tax regime), audit, notifications |
| `employee.left` | People | Off-boarding, payroll runs (final settlement), ESS (access ends after a grace period) |
| `document.uploaded` / `document.verified` / `agreement.signed` | Documents | Employee onboarding, tax (proofs), notifications |
| `compensation.approved` | Compensation ✅ (today an audit entry) | Payroll runs (arrears), notifications, accounting (accruals) |
| `leave.approved` / `attendance.period_closed` | Leave and attendance | Payroll runs (loss of pay) |
| `tax_declaration.submitted` / `tax_proof.verified` | Tax | Payroll runs (TDS projection), notifications |
| `payroll_run.computed` / `payroll_run.approved` | Payroll runs ✅ (today audit entries) | Payslips, payments, filings, accounting, notifications, reports |
| `payslip.published` | Payslips | ESS, notifications |
| `payment_batch.created` / `payment_batch.authorized` / `payment_batch.released` | Payments | Workflow, notifications, audit |
| `payment.settled` / `payment.failed` / `payment.returned` | Payments (from provider webhooks) | Reconciliation, notifications, ESS (payment status) |
| `filing.due` / `filing.submitted` | Statutory filings | Notifications, compliance calendar |
| `tax_form.issued` | Tax | ESS, notifications |

Events carry ids and the facts needed to route them, never salary figures or PII; consumers read details through
the owning module's authorization, so an event can't leak what its reader may not see.

---

## 7. Key end-to-end flows

### 7.1 Employer onboarding

```mermaid
sequenceDiagram
  autonumber
  actor Owner as Employer owner
  participant Site as Sign-up site
  participant API as Core API
  participant KYB as Verification provider
  participant Ops as Operator console
  participant Bill as Billing provider
  Owner->>Site: Register company and first admin
  Site->>API: Create tenant (pending verification)
  API->>KYB: Verify business registration and tax ids
  KYB-->>API: Result (webhook)
  API->>Ops: Queue for review when checks are inconclusive
  Ops->>API: Approve
  API->>Bill: Create subscription for the chosen plan
  API-->>Owner: Welcome email, then set up organisation, entities, pay calendar, bank account
```

### 7.2 Employee onboarding

```mermaid
sequenceDiagram
  autonumber
  actor HR
  participant API as Core API
  participant Notify as Notification hub
  actor Emp as New employee
  participant Docs as Document service
  participant Sign as E-sign provider
  HR->>API: Create hire (role, entity, start date, offered CTC)
  API->>Notify: employee.invited
  Notify-->>Emp: Invitation email
  Emp->>API: Activate account, enter personal, bank and tax details
  Emp->>Docs: Upload identity and education documents
  Docs->>Docs: Malware scan, classify
  API->>Sign: Send employment agreement
  Sign-->>API: Signed (webhook)
  HR->>API: Verify documents and details (workflow step)
  API->>API: employee.activated: record complete, compensation proposed for approval (existing maker-checker)
```

### 7.3 Payroll to payslip to payment

```mermaid
sequenceDiagram
  autonumber
  actor HR as HR (preparer)
  actor Fin as Finance (approver)
  participant Runs as Payroll runs (existing)
  participant Slip as Payslips
  participant Pay as Payments service
  participant Bank as Bank / payout provider
  participant Notify as Notification hub
  actor Emp as Employee (ESS)
  HR->>Runs: Create run, inputs from leave and attendance, compute
  Fin->>Runs: Approve (≠ preparer), run locked
  Runs-->>Slip: payroll_run.approved
  Slip->>Slip: Generate payslip PDFs from the locked snapshot
  Slip-->>Notify: payslip.published
  Notify-->>Emp: Email and in-app: payslip available
  Runs-->>Pay: payroll_run.approved
  Pay->>Pay: Build payment batch per entity and currency, validate bank details
  Fin->>Pay: Authorize release (second approver above a threshold)
  Pay->>Bank: Initiate transfers (idempotency key per payment)
  Bank-->>Pay: Status webhooks: settled / failed / returned
  Pay-->>Notify: payment.settled or payment.failed
  Pay->>Pay: Reconcile against the bank statement
```

### 7.4 A failed payment

```mermaid
stateDiagram-v2
  [*] --> pending: batch authorized
  pending --> submitted: sent to provider
  submitted --> settled: provider confirms
  submitted --> failed: rejected (e.g. invalid account)
  settled --> returned: bank returns funds later
  failed --> needs_details: account details invalid
  failed --> retrying: transient error
  retrying --> submitted: retry with the same idempotency key
  needs_details --> pending: employee or HR corrects details (approved change)
  returned --> needs_details
  settled --> reconciled: matched to bank statement
  reconciled --> [*]
```

Retries reuse the payment's idempotency key, so a timeout can never pay twice. Changing a bank account goes
through an approved change (workflow) and an account check before money moves again.

---

## 8. Multi-country design

The existing engine already separates the country-specific parts. The blueprint turns that into a **country pack**
contract, so adding a country is adding a pack, not changing the core.

```mermaid
flowchart LR
  subgraph Core["Country-neutral core (existing)"]
    RUNS["Payroll runs"] --> ENGINE["Payroll engine"]
    ENGINE --> BREAK["Breakdown and proration"]
  end
  subgraph Packs["Country packs"]
    IN["India ✅<br/>PF, ESI, PT, TDS,<br/>FY rule sets"]
    US["United States ➕<br/>federal, state, local tax,<br/>FICA, W-4 / W-2"]
    UK["United Kingdom ➕<br/>PAYE, NI, RTI"]
    MORE["Further countries ➕"]
  end
  ENGINE --> IN & US & UK & MORE
  IN & US & UK & MORE --> RS[("Rule sets per country<br/>and period, as data")]
```

| Pack part | What it supplies | Today (India) |
|---|---|---|
| Rule sets | Rates, ceilings, slabs, thresholds per period, versioned and validated | ✅ JSON per FY, draft → active → retired |
| Calculators | Statutory deductions and employer contributions behind one interface | ✅ PF, ESI, PT, income tax and TDS projection |
| Tax year and pay calendar | Tax-year boundaries, pay frequencies, cut-offs, holidays | ◐ April–March FY; monthly only |
| Employee fields | Country-specific identifiers and settings, validated | ✅ PAN, UAN, ESI number, work state, regime |
| Forms | Employee declarations and year-end forms | ◐ Declarations (HR-entered); Form 16 missing |
| Filings | Returns and their file formats and due dates | ➕ |
| Payment rails | Bank formats and methods (for example NEFT/RTGS/IMPS in India, ACH in the US, SEPA in Europe) | ➕ |
| Reference data | States/provinces, banks and branch codes, public holidays | ◐ Indian states |

**Legal entities.** A tenant can employ people through several legal entities, each in one country, with its own
registration numbers, pay calendar, bank accounts and filings. A payroll run belongs to one entity and one period.
Today's single "org-wide run per month" (D6) becomes "one run per entity per period"; in a one-entity tenant they are
the same thing.

**Currency and exchange rates.**

- Every amount keeps its currency. Pay is computed and paid in the employee's pay currency; there is no conversion
  inside the engine.
- Exchange rates (source, timestamp) are captured when a run is approved and frozen in its snapshot, used only for
  reporting in the tenant's base currency and for cross-border funding.
- Money stays decimal (`BigDecimal`, strings in JSON) with rounding defined per currency and per component, as today.

**Data residency.** A tenant (or an entity) is pinned to a region where local law requires it; documents and backups
follow the same region.

---

## 9. Multi-tenancy

| Aspect | Design |
|---|---|
| Model | Shared application and database, every business table carrying `tenant_id`. Large or regulated tenants can be given a dedicated database (same schema) when contracts require it |
| Enforcement | Three layers: the tenant is resolved from the session or API key and set for the request and every job; Rails default scoping by tenant; and PostgreSQL row-level security as the backstop, so a missed scope fails closed |
| Authorization | Today's permissions, roles and scopes apply inside a tenant. Operator access to tenant data is a separate, audited, time-limited grant |
| Keys | Sensitive fields (PAN, bank accounts, national ids) encrypted, with per-tenant data keys under a key-management service in the target |
| Configuration | Per-tenant settings and plan features through the configuration service; no tenant-specific code |
| Lifecycle | Pending verification → active → suspended (read-only) → closed (export, then deletion after the legal retention period) |
| Noisy neighbours | Per-tenant rate limits; payroll and notification queues partitioned so one large tenant's payday doesn't delay others |

The existing access model (roles, designations and scopes kept separate, deny by default) is unchanged; tenancy wraps
around it.

---

## 10. Data architecture

| Store | Status | Holds |
|---|---|---|
| PostgreSQL (OLTP) | ✅ | All business data, Solid Queue tables, the outbox, audit log (partitioned by month as it grows) |
| Payments schema | ➕ | Payment batches, instructions, provider transactions, reconciliation matches. Separate credentials; payroll can't write to it |
| Object storage | ◐ | Today: exports on local disk. Target: exports, payslips, tax forms, uploaded documents, bank and filing files, with retention classes and encryption |
| Cache | ➕ | Sessions, permission sets, configuration, reference data |
| Analytics store | ➕ | Read-only copy for cross-period and cross-country reporting |

**Data ownership.** Each module owns its tables and is the only writer. Others read through its services, or keep
their own copy built from its events. Today's tables map onto the modules that already exist: `employees` → People,
`compensations`/`salary_structures` → Payroll configuration, `payroll_*` → Payroll runs, `statutory_rule_sets` →
Country packs, `audit_logs` → Audit.

**Data classification.**

| Class | Examples | Handling |
|---|---|---|
| Restricted | National ids (PAN), bank accounts, salary, tax data, identity documents | Encrypted, masked by default, permission-gated (as `employees.pii.read` today), never in logs, events or email bodies |
| Confidential | Employee records, payroll runs, payslips | Tenant-isolated, audited access |
| Internal | Configuration, reference data | Standard controls |

---

## 11. External systems and integrations

| Category | Purpose | Examples (illustrative) | Pattern |
|---|---|---|---|
| Banks and payout providers | Salary disbursement, status, statements | Corporate banking APIs; payout providers (RazorpayX, Cashfree in India); ACH and SEPA providers; cross-border providers (Wise) | API + webhooks, or bank file upload; statement import for reconciliation |
| Bank-account verification | Check account and name before paying | Penny-drop or account-validation APIs | Synchronous check on account change |
| Email | Transactional email | Amazon SES, Postmark, SendGrid | Provider adapter; delivery and bounce webhooks |
| SMS and push | Security codes, urgent alerts | SMS gateways; web and mobile push | Optional channels in the notification hub |
| Business verification (KYB) | Verify employers | Company-registry and tax-id checks (in India: company and GST records) | Async verification with webhooks; operator review queue |
| Identity verification | Verify employee identity where the law allows | Document checks; in India, consent-based options such as DigiLocker | Consent recorded; minimal data kept |
| E-signature | Agreements and declarations | DocuSign, Aadhaar-based eSign (India) | Envelope API + completion webhook |
| Government and statutory portals | Tax and social-security returns and certificates | India: TDS (TRACES), EPFO, ESIC, state PT portals. US: IRS and state agencies | Generated files; APIs where they exist, upload by a person where they don't |
| Exchange rates | FX for reporting and funding | Central-bank reference rates or a commercial feed | Scheduled fetch, stored with source and time |
| Customer identity providers | SSO for employer staff and employees | Google Workspace, Microsoft Entra ID, Okta | OIDC / SAML |
| Subscription billing | Plans, invoices, payment for the product | Stripe Billing, Chargebee | API + webhooks |
| Accounting | Journal entries for payroll and payments | Tally, Zoho Books, QuickBooks, Xero | Export files or API connectors |
| HR systems | Import employees from an existing HRIS | Through the integration hub | Public API, scheduled sync |
| Legacy spreadsheets | Initial data | The current Excel process | ✅ Existing one-time .xlsx import |

All providers sit behind **adapters** (one interface per category), so a country or customer can use a different
provider without changes to the modules that use it.

---

## 12. Quality attributes

### 12.1 Security

- **Existing and kept:** deny by default; policies checked again in services, not only in controllers; IDOR-safe
  lookups (out of scope → 404); encrypted and masked PII; httpOnly SameSite sessions; maker ≠ checker for
  compensation and payroll; a database lock on approved runs; audit of allowed and denied actions.
- **Added:**
  - tenant isolation with row-level security;
  - MFA for employer staff, required for approvers and anyone who can release payments;
  - step-up authentication before releasing a payment batch or changing bank details;
  - separation of duties for payments (preparer ≠ approver ≠ releaser, configurable thresholds);
  - signed and verified webhooks;
  - per-tenant encryption keys with rotation;
  - malware scanning of uploads;
  - operator access through just-in-time, audited grants;
  - a secrets manager in place of local credentials.

### 12.2 Scalability

- Stateless API and real-time nodes scale horizontally; workers scale per queue (payroll, documents, notifications,
  payments).
- Payroll computation is already batched (about 250 employees per job) and idempotent; the same pattern applies to
  payslip generation and payment batches.
- Paydays are the peak: notification and payslip work is queued, rate-limited per provider and spread out, and never
  blocks a run's approval.
- Reporting moves to the analytics store; the audit log and payroll line items are partitioned by period as they grow.

### 12.3 Maintainability and extensibility

- **Modular monolith first:** clear module boundaries, each owning its data, with events between them. A module is
  extracted into its own service only when it needs to scale or be isolated on its own (payments, notifications and
  documents are the candidates named in §2.1).
- **Rules as data:** statutory values live in versioned rule sets (today's principle), so law changes are
  configuration, reviewed and audited, not deployments.
- **Plug-in points:** country packs, provider adapters, workflow definitions, notification templates and event
  subscribers are all added without changing the modules that use them.
- **Contracts:** versioned public API and event schemas; the internal `/api/v1` stays the clients' contract.
- **Testing:** the existing practice carries over: the engine tested as a pure function against golden cases, pure
  unit tests by layer with a 100% coverage gate, and request specs for authorization paths.

### 12.4 Reliability and compliance

- Outbox and idempotent consumers give at-least-once delivery without double effects; payments use idempotency keys
  end to end.
- Immutable history: locked runs, published payslips, issued tax forms and settled payments are never edited;
  corrections are new records.
- Retention by document class and country; legal holds; data-subject requests handled per applicable privacy law
  (for example India's DPDP Act, GDPR in Europe).
- Backups and restore drills (existing `bin/backup` / `bin/restore`) extend to object storage and the payments schema.

---

## 13. Open architectural questions

These are decisions the blueprint leaves open because they depend on business choices, not on design.

1. **Product model:** is the platform sold to many employers (multi-tenant SaaS, as drawn here), or kept for one
   company with several entities? The design supports both; tenant onboarding and billing only matter for the first.
2. **Payments:** does the platform move money itself, which may bring payment-regulation obligations, or instruct the
   employer's own bank (file or API) with the employer as the payer?
3. **Leave and attendance:** build it, or integrate with an existing time-tracking system and only import paid days
   and loss of pay?
4. **Countries:** which countries after India decide the order of country packs and payment rails.
5. **Statutory filings:** generate files for the employer to submit, or file on their behalf where portals allow it?
6. **Employee identity:** are employees invited by email only, or can they sign in through the employer's SSO?

---

## 14. Summary: existing, partial and new

| Area | ✅ Existing | ◐ Partial | ➕ New |
|---|---|---|---|
| Clients | Employer Admin Console | – | ESS portal, operator console, sign-up site |
| Platform | Authorization, audit log, background jobs | Identity and sessions, reference data, file storage, observability, secrets | Tenant mgmt, configuration and flags, workflow engine, document service, notification hub, event bus, scheduler, integration hub, real-time channel |
| People | Organisation, employee records, data import | Employee onboarding | Employer onboarding, leave and attendance, off-boarding |
| Payroll | Compensation, salary structures, payroll engine, payroll runs, India rule sets, reports and exports, dashboard | Payroll configuration (beyond India), payslips, tax management, multi-country | Reimbursements, loans and advances, full-and-final settlement |
| Money | – | – | Payments and banking, reconciliation (bank), accounting integration, statutory filings, exchange rates |
| Commercial | – | – | Subscription and billing |
