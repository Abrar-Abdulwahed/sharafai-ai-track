# Week 01 — Prompt Engineering Log (`T-C-R-E-I`)

- **Track:** SharafAI · AI Engineering Track — Session 1
- **Field / Focus:** Fullstack Web Development (TypeScript, React/Next.js, Node.js, SQL/PostgreSQL, Docker)
- **Models Compared:** Google Gemini vs. Anthropic Claude (Prompt 2)
- **Repository Target:** `sharafai-ai-track/week-01/prompts.md`

---

## Summary Index

| # | Category | Topic | Evaluation Scope |
|---|---|---|---|
| 1 | **Lab Exercise 2** (`ex2_slow_query.sql`) | MySQL 8.0 Query & Composite Index Optimization (5M rows) | Before / After (`T-C-R-E-I`) |
| 2 | **Fullstack Backend · Model Comparison** | Express/TS Idempotent Checkout API with Zod & Prisma | **Gemini vs. Claude** |
| 3 | **Fullstack Frontend** | Accessible React 19 / Next.js URL-Synced Data Table with `AbortController` | Before / After (`T-C-R-E-I`) |
| 4 | **Fullstack Database Architecture** | Multi-Tenant SaaS PostgreSQL + Prisma Schema & Anti-N+1 Patterns | Before / After (`T-C-R-E-I`) |
| 5 | **Fullstack DevOps** | Multi-Stage Production `Dockerfile` & Compose (`Next.js + Node/Express + Postgres`) | Before / After (`T-C-R-E-I`) |
| Bonus | **Session 1 Prompt Battle** ([battle_urls_sample.txt](week01_lab_starter/battle_urls_sample.txt)) | 1,000,000-URL Streaming Domain Counter (`O(N)`, `urlsplit`, `Counter`) | Locally Verified (`T-C-R-E-I`) |

---

## Prompt 1 — Lab Exercise 2: SQL Query & Index Optimization (`ex2_slow_query.sql`)

**Source:** Week 01 Lab — Exercise 2 (`orders` ~5,000,000 rows + `customers` table)

### 1. Weak Prompt & Response Summary

```text
Make this query faster.

SELECT *
FROM orders
WHERE YEAR(created_at) = 2025
  AND customer_id IN (SELECT id FROM customers WHERE city = 'Damascus')
ORDER BY total DESC;
```

- **Weak Response Summary (Observed):**
  > Rewrote the query using `INNER JOIN`, explicit columns (`o.id, o.customer_id, o.total, o.created_at`), and a sargable `>=` / `<` date range, and suggested `idx_customers_city_id (city, id)` plus `idx_orders_created_at_customer_id (created_at, customer_id)`.
  > **Gaps observed:** (1) Hallucinated `"fix the typo in the subquery (WHERE)"` even though no typo existed; (2) Had to guess the column names and database engine (`PostgreSQL / MySQL 8.0+`) because neither the schema, engine, nor 5M-row scale was provided; (3) Hedged on whether to include `total` in a covering index and added generic `EXPLAIN` advice instead of a concise production spec.

---

### 2. Engineered Prompt (`T-C-R-E-I`) & New Response Summary

````text
[Task & Role]
Act as a Senior Database Performance Engineer. Rewrite the slow SQL query below and design the exact indexes required for production performance.

[Context & Constraints]
- Engine: MySQL 8.0 (InnoDB).
- Schema & Scale:
  - `customers(id INT PRIMARY KEY, name VARCHAR(100), city VARCHAR(50))`
  - `orders(id INT PRIMARY KEY, customer_id INT, total DECIMAL(10,2), created_at DATETIME)` — ~5,000,000 rows.
- Specific bottlenecks to resolve:
  1. `YEAR(created_at) = 2025` is non-sargable and blocks index usage on `created_at`.
  2. `SELECT *` causes unnecessary table I/O and bloats the `ORDER BY total DESC` sort buffer.
  3. Replace the `IN (SELECT ...)` subquery with an explicit `INNER JOIN` or `EXISTS`.
- Constraint: Use a half-open `DATETIME` range (`>= '2025-01-01 00:00:00'` and `< '2026-01-01 00:00:00'`) so timestamps on December 31 are not missed.

[References]
```sql
SELECT *
FROM orders
WHERE YEAR(created_at) = 2025
  AND customer_id IN (SELECT id FROM customers WHERE city = 'Damascus')
ORDER BY total DESC;
```

[Format]
1. Optimized SQL query with explicit column selection.
2. `CREATE INDEX` statements with a 1-line justification for each index.
3. Exactly 3 concise bullet points explaining why the rewritten query and indexes are faster.
````

- **New Response Summary (Observed):**
  > Returned the exact 3 sections requested with zero extra commentary: (1) an `INNER JOIN` query selecting explicit columns (`o.id, o.customer_id, o.total, o.created_at`) and half-open `DATETIME` bounds (`>= '2025-01-01 00:00:00'` and `< '2026-01-01 00:00:00'`); (2) two InnoDB-aware indexes—`idx_customers_city_id (city, id)` and covering index `idx_orders_created_at_customer_total (created_at, customer_id, total)` (leveraging InnoDB's implicit `id` primary key suffix); and (3) 3 concise bullets explaining sargable range scans, sort-buffer/covering-index savings, and optimizer join visibility.

---

### 3. Evaluate → Iterate (Prompt Design & Observed Run Comparison)

| Iteration | Prompt Change | Risk Addressed / Impact |
|---|---|---|
| **V1 (Weak)** | Asked "make this query faster" with no engine, schema, or scale. | Observed: hallucinated `"fix the typo in the subquery (WHERE)"`, gave generic PostgreSQL/MySQL advice, hedged on including `total` in the index, and appended an unrequested `EXPLAIN` walkthrough. |
| **V2 (Initial T-C-R-E-I)** | Added Role, MySQL 8.0, 5M-row scale, and asked to remove `YEAR()`, `SELECT *`, and `IN (...)`. | Risk: `<= '2025-12-31'` can still exclude `2025-12-31 12:00:00` rows on `DATETIME` columns. |
| **V3 (Final T-C-R-E-I)** | Added half-open range constraint (`>= '2025-01-01 00:00:00'` and `< '2026-01-01 00:00:00'`) and locked output to SQL + indexes + 3 bullets. | Eliminates `DATETIME` boundary gaps and enforces copy-pasteable migration SQL with focused index rationale. |

- **Actual Run Observation:** Compared to the weak run, the engineered prompt eliminated the hallucinated typo claim and unrequested `EXPLAIN` section, strictly honored the 3-section `[Format]`, and upgraded `idx_orders_created_at_customer_id` into an InnoDB-specific covering index `(created_at, customer_id, total)` that avoids extra clustered-table lookups. *(Bonus architectural note: if `city = 'Damascus'` is much more selective than the 2025 date range, `(customer_id, created_at, total)` can outperform `(created_at, customer_id, total)` by using an equality seek on `customer_id` before the date range.)*

---

### 4. Why the Engineered Prompt Is Better

1. **Sargability Constraint:** Calling out `YEAR(created_at)` explicitly steers the model to B-tree-friendly range predicates (`>=` / `<`) rather than cosmetic SQL edits.
2. **Engine & Scale Grounding:** Specifying MySQL 8.0 InnoDB and 5,000,000 rows pushed the model to design a true InnoDB covering index `(created_at, customer_id, total)` referencing InnoDB's appended primary key `id`, rather than guessing across PostgreSQL and MySQL.
3. **Strict Output Format:** Requesting query + `CREATE INDEX` + 3 bullets eliminated filler (`EXPLAIN` boilerplate) and kept every line focused and verifiable.

---

## Prompt 2 — Fullstack Backend (Model Comparison: Gemini vs. Claude): Idempotent & Secure Checkout Endpoint

**Domain:** Fullstack Backend Engineering (Node.js / Express + TypeScript)
**Comparison Focus:** Comparing **Google Gemini** vs. **Anthropic Claude** on the exact same engineered prompt.

### 1. Weak Prompt & Response Summary

```text
Write an Express API route for creating an order when a user checks out.
```

- **Weak Response Summary (Gemini vs. Claude):**
  - **Gemini (Weak):** Generated CommonJS JavaScript (`express.Router`) using a Sequelize-style ORM (`Product.findAll`, `Product.decrement`), charged a mock `paymentGateway` *before* starting `db.transaction`, checked `product.stock < item.quantity` outside the transaction without an atomic `stock >= qty` update guard (leaving an overselling race condition), and omitted Zod validation and `Idempotency-Key` implementation (only mentioning idempotency in a footnote).
  - **Claude (Weak):** Generated CommonJS JavaScript using `pg` Pool + `zod`, and already included `Idempotency-Key` (`23505` conflict recovery), sorted `FOR UPDATE` row locks inside `BEGIN`/`COMMIT`, and server-side totals. However, it did not use TypeScript or Prisma, used `{ error, details }` instead of `{ data, error }`, leaked `parsed.error.flatten()` details, and passed unexpected `500` errors to `next(err)`.

---

### 2. Engineered Prompt (`T-C-R-E-I`) & Model Comparison

```text
[Task & Role]
Act as a Principal Backend Security & TypeScript Engineer. Implement a production-ready `POST /api/v1/orders` Express route handler for order checkout.

[Context & Constraints]
- Stack: Node.js 20, Express 4, TypeScript (strict mode), Zod for request validation, Prisma Client (`prisma`) for PostgreSQL transactions.
- Security & Reliability Requirements:
  1. Require an authenticated user attached to `req.user.userId` (return `401` if missing).
  2. Validate body with Zod (`items: Array<{ productId: string; quantity: int >= 1 && <= 50 }>`) and require an `Idempotency-Key` header (`400` if missing).
  3. Prevent duplicate order creation when the same `(userId, idempotencyKey)` is retried by returning the existing order (`200`) instead of charging twice.
  4. Never trust prices from the client: query authoritative product prices & stock inside `prisma.$transaction`, decrement stock atomically (`where: { id, stock: { gte: qty } }`), and return `409 Conflict` if stock is insufficient.
  5. Do not leak internal stack traces or database errors to clients.
- Assume an express rate-limiting middleware is already mounted upstream; keep this module focused on schema, handler, and explicit HTTP error mapping.

[References]
Return deterministic JSON responses using `{ data, error }` envelope:
- Success created: `201 { data: { orderId, totalCents, status }, error: null }`
- Validation / Business Error: `4xx { data: null, error: { code, message } }`

[Format]
1. Complete TypeScript file (`checkout.route.ts`) with zero `any` types.
2. A short 4-bullet security checklist verifying how each constraint was enforced.
```

- **New Response Summary & Side-by-Side Comparison (`Gemini` vs. `Claude`):**

| Evaluation Criterion | Google Gemini | Anthropic Claude |
|---|---|---|
| **Type Safety (Zero `any`)** | Zero `any`; uses `AuthenticatedRequest` cast (`req as AuthenticatedRequest`), `ApiEnvelope<T>`, and `Prisma.TransactionClient`. Instantiates `new PrismaClient()` directly inside the route module. | Zero `any`; uses `declare global` augmentation on `Express.Request`, `as const satisfies Prisma.OrderSelect`, `.strict()` Zod schemas (rejecting extra fields like `price`), and imports shared `prisma`. |
| **Server-Side Price & Atomic Stock Guard** | Aggregates duplicate `productId` quantities, uses `updateMany` with `stock: { gte: requestedQty }`, and maps failures to `409`. However, computes `totalCents` from an earlier `findMany` read and does **not** sort `productIds` (possible multi-item deadlock risk). | Sorts `items` deterministically by `productId` to prevent lock deadlocks, uses atomic `tx.product.update({ where: { id, stock: { gte: quantity } }, select: { priceCents: true } })` catching `P2025` → `409`, and guards `totalCents <= MAX_INT32` (`422`). |
| **Idempotency Handling (`200` vs `201`)** | Pre-checks `findUnique` outside `$transaction` (`200`) and catches `P2002` in the outer `catch` to replay (`200`). | Pre-checks inside `$transaction`, wraps `createOrder` in `resolveOrder` catching `P2002` → `200`, validates header characters via regex, and documents the payload-fingerprint limitation. |
| **Error Envelope & No Stack Leak** | Consistently returns `{ data, error }` across `200/201/400/401/404/409/500`, with a generic `500` message (though omits server-side `console.error` logging). | Consistently returns `{ data, error }` across `200/201/400/401/404/409/422/500`, returns a generic `500` message, and logs raw errors server-side via `console.error`. |
| **Conciseness & Format Adherence** | Strictly delivered both requested parts: a single `checkout.route.ts` file + the exact 4-bullet Security Checklist. | Delivered a clean, modular `checkout.route.ts` (319 lines with exported `checkoutHandler` and `checkoutRouter`), omitting the trailing 4-bullet checklist in the captured file. |

- **Winner & Key Difference:** **Technical Winner: Claude** for stronger concurrency & TypeScript safety (sorted lock order preventing deadlocks, atomic `update` reading `priceCents` at decrement time, `.strict()` Zod rejecting client `price`, `satisfies`, `MAX_INT32` overflow guard, and `{ maxWait, timeout }` transaction bounds). **Format & Duplicate-Merge Winner: Gemini** for explicitly including the 4-bullet Security Checklist and aggregating duplicate `productId` lines.

---

### 3. Evaluate → Iterate (Prompt Design & Observed Run Comparison)

| Iteration | Prompt Change | Risk Addressed / Impact |
|---|---|---|
| **V1 (Weak)** | Single sentence asking for a checkout Express route. | Observed: **Gemini** wrote JS with an overselling race condition (checked stock before charging card, outside DB transaction) and skipped Zod & `Idempotency-Key`; **Claude** added `pg` row locking and idempotency but lacked TS, Prisma, `{ data, error }`, and leaked Zod flatten details. |
| **V2 (Initial T-C-R-E-I)** | Added TypeScript, Zod, Prisma, and authentication constraints. | Risk: concurrent checkouts can still oversell stock or double-charge on network retries without atomic guards. |
| **V3 (Final T-C-R-E-I)** | Explicitly constrained `Idempotency-Key`, atomic `stock: { gte: qty }` inside `$transaction`, `{ data, error }` reference envelope, and zero `any`. | Both models jumped to strict TypeScript + Prisma + atomic stock guards + `P2002` idempotency recovery + `{ data, error }`, while revealing subtle architectural differences (Claude added deterministic lock sorting & `.strict()` Zod; Gemini strictly followed the 4-bullet format). |

- **Actual Run Observation:** Comparing weak vs. engineered runs showed the biggest jump on **Gemini** (eliminating its pre-transaction stock check & payment-before-lock bug and adding Zod + `Idempotency-Key` + strict TS). Between the two engineered outputs, **Claude** produced stronger database concurrency & TypeScript engineering (sorted lock ordering to prevent deadlocks, atomic `update` returning `priceCents`, `.strict()` Zod schemas, `MAX_INT32` guard, transaction timeouts), whereas **Gemini** followed the exact 2-part output format (including the 4-bullet checklist) and safely handled duplicate `productId` lines by aggregating quantities instead of rejecting them. *(Next prompt refinement if iterating further: explicitly specify how duplicate `productId` entries should be handled—merge vs. `400`—and require sorted `productIds` before row updates to eliminate deadlocks across all models.)*

---

### 4. Why the Engineered Prompt Is Better

1. **Threat-Model Constraints:** Explicitly banning client-supplied prices and requiring atomic stock checks addresses real e-commerce vulnerabilities rather than just syntax.
2. **Reference Envelope (`{ data, error }`):** Providing an exact JSON contract eliminates inconsistent error payloads across endpoints.
3. **Clean Benchmark for Model Comparison:** Binary constraints (strict TS, `401`/`400`/`409` status codes, idempotency, 4-bullet checklist) make differences between Gemini and Claude objectively measurable.

---

## Prompt 3 — Fullstack Frontend: Accessible URL-Synced Data Table (React / Next.js)

**Domain:** Fullstack Frontend Engineering (Next.js App Router, React, TypeScript, Tailwind CSS)

### 1. Weak Prompt & Response Summary

```text
Make me a React table component with search and pagination.
```

- **Weak Response Summary (Observed):**
  > Generated a styled JavaScript component (`DataTable.jsx`) with a hardcoded 24-row mock team dataset (`ID`, `Member`, `Role`, `Department`, `Status`, `Joined Date`), real-time client-side filtering, page-size selector (`5/10/15/25`), pagination buttons, and column sorting.
  > **Gaps observed:** (1) Used JavaScript instead of TypeScript and invented mock team data instead of connecting to an API contract (`GET /api/v1/orders`); (2) Filtered only in local memory/state with no URL query sync (`useSearchParams`), so reload/sharing loses filters and page state; (3) Omitted async lifecycle states (loading skeleton, API error + retry), debouncing, `AbortController` race-condition protection, and explicit WCAG ARIA specifications (`aria-sort`, `aria-live`).

  ![Weak Prompt UI Output (DataTable.jsx)](assets/prompt3_weak_ui.png)

---

### 2. Engineered Prompt (`T-C-R-E-I`) & New Response Summary

```text
[Task & Role]
Act as a Senior Frontend Architect specializing in React 19, Next.js App Router, and WCAG Accessibility. Build a reusable, type-safe `OrdersTable` client component with URL-synced search, sorting, and pagination.

[Context & Constraints]
- Stack: React 19, Next.js 15+ App Router (`useSearchParams`, `useRouter`, `usePathname`), TypeScript (strict), Tailwind CSS.
- Functional & Performance Constraints:
  1. Sync `q` (search), `page`, and `sort` (`asc` | `desc`) with URL query parameters so page reloads and shared links preserve table state.
  2. Debounce search input by 300ms and reset `page=1` whenever the search query changes.
  3. Prevent stale out-of-order fetch responses using `AbortController` on request cleanup.
  4. Handle all 4 UI states cleanly: Loading (skeleton rows matching column count), Empty (helpful reset-filter CTA), Error (retry button), and Data.
  5. Accessibility: semantic `<table>`, `<th scope="col" aria-sort="...">`, `aria-live="polite"` status summary for screen readers, and keyboard-accessible pagination buttons with `aria-label`.
- Keep all code self-contained without third-party table libraries (no TanStack Table).

[References]
Expected API response contract:
`GET /api/v1/orders?q=...&page=1&limit=10&sort=desc`
returns `{ items: Array<{ id: string; customerName: string; totalCents: number; status: "PENDING" | "PAID" | "CANCELLED"; createdAt: string }>, totalCount: number, page: number, totalPages: number }`.

[Format]
1. Complete `OrdersTable.tsx` component with strict TypeScript interfaces.
2. Short table mapping each edge case (race condition, empty filter, keyboard navigation) to the exact line/hook handling it.
```

- **New Response Summary (Observed):**
  > Delivered both requested artifacts: (1) a complete `"use client"` `OrdersTable.tsx` component with strict TypeScript interfaces (`Order`, `OrdersApiResponse`, `OrdersTableProps`), URL-synced `q`/`page`/`sort` via `useSearchParams` + `router.replace`, 300ms debounced search resetting `page=1`, `AbortController` cleanup with a `!controller.signal.aborted` loading guard, all 4 UI states (skeleton rows, error + retry, empty + reset filter CTA, populated `Intl` formatted rows), and WCAG attributes (`aria-live="polite"`, `aria-sort`, `<th scope="col">`, `<nav aria-label>`, keyboard focus rings), plus a Next.js App Router `<Suspense>` reminder; and (2) the 6-row Edge Case & Implementation Mapping table.

---

### 3. Evaluate → Iterate (Prompt Design & Observed Run Comparison)

| Iteration | Prompt Change | Risk Addressed / Impact |
|---|---|---|
| **V1 (Weak)** | Asked generically for a React table with search & pagination. | Observed: generated `DataTable.jsx` with a hardcoded 24-row mock team dataset, local client-side filtering only, no URL persistence, no async loading/error states, no `AbortController`, and no ARIA specs. |
| **V2 (Initial T-C-R-E-I)** | Added Next.js `useSearchParams`, TypeScript, and Tailwind. | Risk: rapid typing can trigger out-of-order API responses or keep `page=5` after narrowing a search query. |
| **V3 (Final T-C-R-E-I)** | Added 300ms debounce + `page=1` reset, `AbortController`, exact API contract reference, and semantic `<table>` / `aria-sort` / `aria-live` rules. | Produced a real API-backed `OrdersTable.tsx` with race-condition protection, reload persistence, complete UI states, and the exact edge-case mapping table. |

- **Actual Run Observation:** Moving from the weak prompt to `T-C-R-E-I` transformed the output from a static mock `DataTable.jsx` prototype into a production-ready Next.js App Router `OrdersTable.tsx` wired to `GET /api/v1/orders`, adding URL query sync, `AbortController` cleanup, skeleton/error/empty states, and screen-reader attributes. *(Minor review catch for a follow-up iteration: when `currentPage === 1`, the disabled Previous button's `aria-label` renders `"Go to previous page, page 0"`, which can be fixed by clamping `Math.max(1, currentPage - 1)`.)*

---

### 4. Why the Engineered Prompt Is Better

1. **Concrete API Contract as Reference:** Giving the exact `GET /api/v1/orders` payload stops the model from inventing mismatched mock field names.
2. **Explicit Failure-Mode Prevention:** Naming `AbortController` and `page=1` reset on query change prevents two classic React pagination bugs before code is even generated.
3. **Complete State Coverage:** Requiring Loading, Empty, Error, and Data states ensures the UI never renders a blank screen on edge cases.

---

## Prompt 4 — Fullstack Database Architecture: Multi-Tenant SaaS Schema (PostgreSQL + Prisma)

**Domain:** Fullstack Data Layer & Backend Architecture (PostgreSQL, Prisma ORM)

### 1. Weak Prompt & Response Summary

```text
Design a database schema for a SaaS app with users, workspaces, and logs.
```

- **Weak Response Summary (Observed):**
  > Generated raw SQL DDL for `users`, `workspaces`, `workspace_members`, and `activity_logs`, plus a general design-decisions table and next-step tips.
  > **Gaps observed:** (1) Labeled as `"PostgreSQL / MySQL"` yet used MySQL-only syntax (`BIGINT UNSIGNED ... AUTO_INCREMENT`, `ON UPDATE CURRENT_TIMESTAMP`, `JSON`) that fails in PostgreSQL; (2) Used loose `VARCHAR` strings instead of enums for `role` and `plan_tier`; (3) Created a dual ownership source of truth (`workspaces.owner_user_id` alongside `workspace_members.role = 'owner'`); (4) Missing Prisma models, anti-N+1 query code, and a `(user_id, workspace_id)` index for listing a user's workspaces.

---

### 2. Engineered Prompt (`T-C-R-E-I`) & New Response Summary

```text
[Task & Role]
Act as a Senior Backend & Database Architect. Design a normalized PostgreSQL schema using Prisma (`schema.prisma`) for a B2B multi-tenant SaaS application, plus one anti-N+1 query example.

[Context & Constraints]
- Core Entities & Rules:
  1. `User`: `id` (UUID), unique `email`, `name`, `createdAt`.
  2. `Workspace`: `id` (UUID), unique `slug`, `name`, `plan` enum (`FREE`, `PRO`, `ENTERPRISE`), `createdAt`.
  3. `Membership` (join table for RBAC): `role` enum (`OWNER`, `ADMIN`, `MEMBER`, `VIEWER`), unique constraint on `(workspaceId, userId)` so a user cannot have duplicate memberships in the same workspace.
  4. `AuditLog`: immutable event log (`workspaceId`, `actorId` nullable via `SetNull` if user deleted, `action`, `metadata` JSONB, `createdAt`).
- Data Integrity & Performance Constraints:
  - Define explicit `onDelete` behavior on every relation (`Cascade` for workspace memberships, `SetNull` for audit actor so compliance history survives user deletion).
  - Add composite indexes tuned for: (a) listing all workspaces for a user, and (b) paginating a workspace's audit logs ordered by `createdAt DESC`.
  - Include a TypeScript Prisma query helper `getUserWorkspacesWithRole(userId)` that fetches workspaces + role in a single round-trip (avoiding N+1 queries).

[References]
Target ORM: Prisma v5+ with `provider = "postgresql"`.

[Format]
1. Complete `schema.prisma` models and enums.
2. TypeScript query snippet `getUserWorkspacesWithRole(userId)`.
3. A 4-row table explaining each `@@index` / `@@unique` and `onDelete` choice.
```

- **New Response Summary (Observed):**
  > Delivered the exact 3 requested artifacts: (1) complete PostgreSQL `schema.prisma` using `@db.Uuid`, `@db.Timestamptz(3)`, `@db.JsonB`, `WorkspacePlan` and `MembershipRole` enums, `@@unique([workspaceId, userId])`, `@@index([userId, workspaceId])`, `@@index([workspaceId, createdAt(sort: Desc)])`, and `onDelete: Cascade` vs `SetNull`; (2) `getUserWorkspacesWithRole(userId)` returning `UserWorkspaceDTO[]` via a single `prisma.membership.findMany` query with nested `select`; and (3) the exact 4-row table explaining every index, unique constraint, and `onDelete` policy.

---

### 3. Evaluate → Iterate (Prompt Design & Observed Run Comparison)

| Iteration | Prompt Change | Risk Addressed / Impact |
|---|---|---|
| **V1 (Weak)** | Generic ask for users, workspaces, and logs schema. | Observed: produced invalid hybrid SQL (MySQL `AUTO_INCREMENT`/`UNSIGNED` syntax labeled for PostgreSQL), `VARCHAR` roles/plans, no Prisma or TS query code, and lacked a `(user_id, workspace_id)` index. |
| **V2 (Initial T-C-R-E-I)** | Specified Prisma + PostgreSQL and multi-tenant entities. | Risk: cascade deletion could wipe `AuditLog` compliance records when a user is deleted, and log pagination may lack a composite index. |
| **V3 (Final T-C-R-E-I)** | Enforced `onDelete: SetNull` on `AuditLog.actor`, `@@unique([workspaceId, userId])`, `(workspaceId, createdAt(sort: Desc))` index, and an anti-N+1 Prisma query. | Eliminated dialect ambiguity, switched to strict Postgres types/enums, added the `userId`-leading composite index, and produced the exact 3-part output format. |

- **Actual Run Observation:** Moving from the weak prompt to `T-C-R-E-I` eliminated the broken MySQL/PostgreSQL hybrid DDL and dual-owner modeling, enforced strict PostgreSQL Prisma types (`@db.Uuid`, `@db.JsonB`, enums), and added the missing `@@index([userId, workspaceId])` plus single-query `getUserWorkspacesWithRole`. *(Minor production review note: `getUserWorkspacesWithRole` instantiates `new PrismaClient()` inside the snippet—in a real app, import a shared singleton `prisma` instance to avoid exhausting connection pools.)*

---

### 4. Why the Engineered Prompt Is Better

1. **Compliance-Aware Constraints:** Explicitly choosing `SetNull` on `AuditLog.actor` vs. `Cascade` on `Membership` prevents accidental audit-trail destruction.
2. **Query-Driven Indexing:** Describing the two concrete access patterns forces the model to align `@@index` definitions with real runtime queries.
3. **Schema + Consumer Verification:** Requiring the TypeScript `getUserWorkspacesWithRole` helper validates that the schema ergonomics actually avoid N+1 round-trips.

---

## Prompt 5 — Fullstack DevOps: Production Multi-Stage Dockerfile & Compose Optimization

**Domain:** Fullstack Deployment & Containerization (Docker, Next.js + Node/Express + PostgreSQL)

### 1. Weak Prompt & Response Summary

```text
Write a Dockerfile for my Next.js and Node backend app with Postgres.
```

- **Weak Response Summary (Observed):**
  > Generated separate multi-stage `Dockerfile` definitions for Next.js and Node (`node:22-alpine`) plus a `docker-compose.yml` (`postgres:17-alpine`) and a short `.dockerignore`.
  > **Gaps observed:** (1) Hardcoded plaintext credentials (`POSTGRES_PASSWORD: change_me_in_prod` and `DATABASE_URL`) directly inside `docker-compose.yml`; (2) Exposed Postgres port `5432:5432` on the host with no isolated Docker network; (3) Guessed `./frontend` and `./backend` folder paths instead of `./web` and `./api`, copied the entire backend `./` directory into the runner stage, and provided a minimal `.dockerignore` missing logs, docs, tests, and `!.env.example`.

---

### 2. Engineered Prompt (`T-C-R-E-I`) & New Response Summary

```text
[Task & Role]
Act as a Senior DevOps & Container Security Engineer. Create a production-hardened multi-stage `Dockerfile` for a Next.js TypeScript frontend and a `docker-compose.yml` orchestrating the Next.js web app, Node/Express API, and PostgreSQL 16.

[Context & Constraints]
- Image Optimization & Caching:
  - Use a 3-stage `Dockerfile` (`deps`, `builder`, `runner`) on `node:20-alpine`.
  - Copy `package.json` and `package-lock.json` BEFORE source code so `npm ci` layer caching is preserved.
  - Assume `next.config.js` enables `output: "standalone"` so the final `runner` stage only copies `.next/standalone`, `.next/static`, and `public`.
- Security & Reliability Constraints:
  - Final `runner` stage must run as a non-root user (`nextjs:nodejs`, UID 1001).
  - Never hardcode database passwords or secrets in Compose—reference environment variables (`${POSTGRES_PASSWORD:?}`) and include a `.dockerignore` snippet.
  - Add `healthcheck` to `postgres` (`pg_isready`) and make `api` `depends_on: postgres: condition: service_healthy`.
  - Persist Postgres data in a named Docker volume.

[References]
Workspace layout:
- `./web` (Next.js app, port 3000)
- `./api` (Express TypeScript API, port 4000, assumes `./api/Dockerfile` exists)

[Format]
1. `web/Dockerfile`
2. `.dockerignore`
3. `docker-compose.yml`
4. Short 3-bullet summary quantifying how layer caching, standalone output, and non-root execution improve security and image size.
```

- **New Response Summary (Observed):**
  > Delivered all 4 requested artifacts matching the exact `./web` and `./api` layout and target versions (`node:20-alpine`, `postgres:16-alpine`): (1) a 3-stage `web/Dockerfile` (`deps` copying `web/package*.json` with a BuildKit `/root/.npm` cache mount, `builder`, and `runner` as `nextjs:nodejs` UID 1001 copying only `public`, `.next/standalone`, and `.next/static`); (2) a comprehensive root `.dockerignore` (preserving `!.env.example`); (3) a hardened `docker-compose.yml` using fail-fast `${POSTGRES_* :?}` env vars, `pg_isready` healthcheck + `condition: service_healthy`, isolated `app_internal` bridge network (no exposed DB port), `read_only: true`, `no-new-privileges`, and `cap_drop: ALL`; and (4) the exact 3-bullet impact summary covering layer caching, standalone image size reduction, and non-root container hardening.

---

### 3. Evaluate → Iterate (Prompt Design & Observed Run Comparison)

| Iteration | Prompt Change | Risk Addressed / Impact |
|---|---|---|
| **V1 (Weak)** | Asked for a combined Dockerfile for Next.js + Node + Postgres. | Observed: hardcoded `change_me_in_prod` credentials in Compose, exposed `5432:5432` to the host, guessed `./frontend` and `./backend` paths, and wrote a minimal `.dockerignore`. |
| **V2 (Initial T-C-R-E-I)** | Separated services into `docker-compose.yml` and requested Alpine multi-stage build. | Risk: hardcoded sample passwords in Compose or API container starting before Postgres accepts connections. |
| **V3 (Final T-C-R-E-I)** | Enforced `output: "standalone"`, `package*.json` copy ordering, non-root UID `1001`, `${POSTGRES_PASSWORD:?}` fail-fast env syntax, and `service_healthy` dependency. | Eliminated hardcoded secrets and host DB exposure, matched `./web` + `./api` and `node:20-alpine` / `postgres:16-alpine`, and added BuildKit cache mounts plus read-only/capability hardening. |

- **Actual Run Observation:** Replacing the weak prompt with `T-C-R-E-I` eliminated hardcoded `change_me_in_prod` passwords, removed host `5432` port exposure via an internal `app_internal` network, aligned exact folder paths (`./web`, `./api`) and base images (`node:20-alpine`, `postgres:16-alpine`), and delivered all 4 requested outputs cleanly. *(Follow-up review catches for a V4 iteration: `NEXT_PUBLIC_API_URL` must be passed via `build.args` + `ARG` in `web/Dockerfile`—not just runtime `environment`—because Next.js inlines `NEXT_PUBLIC_*` at build time; `read_only: true` on `web` also needs a `tmpfs` mount for `/app/.next/cache` if ISR/image caching is used; and the `%`/MB savings in bullet 4 should be treated as rule-of-thumb estimates until measured with `docker build` / `docker images`.)*

---

### 4. Why the Engineered Prompt Is Better

1. **Architecture Separation:** Separating container build (`web/Dockerfile`) from service orchestration (`docker-compose.yml`) enforces one-process-per-container best practices.
2. **Cache & Size Controls:** Specifying `package-lock.json` copy ordering and Next.js `standalone` output directly controls build speed and final image footprint.
3. **Operational Safety:** Requiring non-root execution, `.dockerignore`, no hardcoded secrets, and `pg_isready` healthchecks eliminates the most common fullstack Docker deployment pitfalls.

---

## Bonus — Session 1 Prompt Battle: 1,000,000-URL Streaming Domain Counter

**Source:** Session 1 Part 2 — Prompt Battle ([battle_urls_sample.txt](week01_lab_starter/battle_urls_sample.txt))

### 1. Weak Prompt (Baseline Design Risk)

```text
Write a Python script to extract and count unique domains from a file of 1,000,000 URLs.
```

- **Typical Weak-Prompt Risks:** Often calls `file.readlines()` (loading the full file into memory), uses fragile string splitting (`url.split('/')[2]`) that breaks on missing schemes/ports/uppercase, forgets to strip `m.` alongside `www.` (splitting `m.stackoverflow.com` and `www.stackoverflow.com`), or crashes on malformed lines.

---

### 2. Engineered Prompt (`T-C-R-E-I`)

```text
[Task & Role]
Act as a Senior Python Performance Engineer. Write a production-ready Python script that reads a file of ~1,000,000 URLs (one URL per line) and outputs each unique normalized domain with its frequency count, sorted from most frequent to least frequent.

[Context & Constraints]
- Scale & Memory Efficiency:
  - Input size is ~1,000,000 lines with heavy domain duplication.
  - Process in a single O(N) streaming pass line-by-line (`for line in file:`), NEVER loading the full file (`readlines()`, `read()`) into memory.
- Required Standard Library Tools:
  - Use `urllib.parse.urlsplit` (or `urlparse`) and `collections.Counter` (no third-party packages).
- Normalization & Edge-Case Rules:
  - Ignore empty lines and comment lines starting with `#`.
  - Unify `http://` and `https://`, normalize hostnames to lowercase, strip port numbers and trailing dots.
  - Handle URLs missing a scheme by prepending `http://` before parsing.
  - Strip leading mobile/web prefixes (`www.`, `m.`, `mobile.`) so `https://www.wikipedia.org/`, `http://m.wikipedia.org/`, and `https://wikipedia.org/` all normalize to `wikipedia.org`. Do NOT strip meaningful subdomains such as `docs.python.org`.
  - Gracefully skip malformed URLs (e.g., invalid IPv6 brackets, whitespace in host, missing domain dot) using `try/except ValueError` without crashing.

[References]
Sample input lines:
# Prompt Battle sample
http://medium.com/
https://m.stackoverflow.com/watch?v=abc
http://www.stackoverflow.com/search?q=ai
http://www.docs.python.org/
https://docs.python.org/learn/ml

[Format]
Return only clean, runnable Python 3.10+ code with type hints, a `count_domains(filepath: str) -> list[tuple[str, int]]` function, and a CLI `if __name__ == "__main__":` entrypoint accepting a file path argument (defaulting to `week-01/week01_lab_starter/battle_urls_sample.txt`) and printing `domain: count` sorted descending.
```

---

### 3. Evaluate → Iterate & Locally Verified Implementation

| Iteration | Prompt Change | Risk Addressed / Impact |
|---|---|---|
| **V1 (Weak)** | Asked generally to count domains from 1M URLs. | Risk: full-file `readlines()` memory bloat, unnormalized `www.`/`m.`, and uncaught `ValueError` on malformed inputs. |
| **V2 (Initial T-C-R-E-I)** | Added `O(N)` streaming, `urllib.parse`, `collections.Counter`, and `www.` stripping. | Risk: `battle_urls_sample.txt` also contains `m.` prefixes (`m.stackoverflow.com`, `m.kaggle.com`) that stay fragmented unless explicitly normalized. |
| **V3 (Final T-C-R-E-I)** | Added explicit `www.` / `m.` / `mobile.` leading-prefix rule while preserving `docs.python.org`, `#` comment skipping, missing-scheme fallback, and `HOST_RE` validation. | Consolidates all 40 valid sample URLs cleanly into 10 normalized domains in a single streaming `O(N)` pass. |

```python
from collections import Counter
import re
import sys
from urllib.parse import urlsplit

HOST_RE = re.compile(
    r"^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$"
)
STRIP_PREFIXES = ("www.", "m.", "mobile.")


def normalize_domain(raw_url: str) -> str | None:
    line = raw_url.strip()
    if not line or line.startswith("#"):
        return None
    if "://" not in line:
        line = "http://" + line
    try:
        host = urlsplit(line).hostname
    except ValueError:
        return None
    if not host:
        return None
    host = host.lower().rstrip(".")
    for prefix in STRIP_PREFIXES:
        if host.startswith(prefix):
            host = host[len(prefix):]
            break
    if not HOST_RE.fullmatch(host):
        return None
    return host


def count_domains(filepath: str) -> list[tuple[str, int]]:
    counts: Counter[str] = Counter()
    with open(filepath, "r", encoding="utf-8", errors="ignore") as f:
        for line in f:
            domain = normalize_domain(line)
            if domain is not None:
                counts[domain] += 1
    return counts.most_common()


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else "week-01/week01_lab_starter/battle_urls_sample.txt"
    for domain, count in count_domains(path):
        print(f"{domain}: {count}")
```

**Locally Verified Output on `week-01/week01_lab_starter/battle_urls_sample.txt` (40 valid URLs → 10 unique domains):**
`kaggle.com: 6`, `stackoverflow.com: 5`, `wikipedia.org: 5`, `sharafai.example: 5`, `huggingface.co: 4`, `youtube.com: 4`, `arxiv.org: 4`, `medium.com: 3`, `github.com: 2`, `docs.python.org: 2`.

---

### 4. Why the Engineered Prompt Is Better

1. **Streaming Memory Bound (`O(N)` time, `O(U)` memory):** Explicitly forbidding `read()`/`readlines()` prevents loading 1M lines into RAM; `Counter` stores only unique domains `U`.
2. **Standard-Library Grounding:** Requesting `urllib.parse.urlsplit` and `collections.Counter` avoids naive regex URL parsers and unnecessary dependencies.
3. **Sample-Aware Normalization Rules:** Defining how to handle `http`/`https`, `www.`/`m.`/`mobile.`, meaningful subdomains (`docs.python.org`), `#` comments, and malformed URLs targets 20/20 on every grading criterion.
