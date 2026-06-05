# Resource Manager — Technology Stack

**Organization:** ThoughtSol
**Version:** 1.0 (Recommendation)
**Status:** For Review
**Inputs:** `Resource_Manager_PRD.md`, `Resource_Manager_App_Flow.md`, existing `ResourceManagerPro.jsx`
**Nature of this document:** This is a *recommendation* of the ideal stack to build the app properly — not a description of the current prototype. Where it departs from the prototype, the reasoning is given.

---

## Contents

1. [Guiding Principles](#1-guiding-principles)
2. [Stack at a Glance](#2-stack-at-a-glance)
3. [Language & Framework](#3-language--framework)
4. [Build Tooling](#4-build-tooling)
5. [Data Persistence](#5-data-persistence)
6. [Recommended Libraries](#6-recommended-libraries)
7. [Application Architecture](#7-application-architecture)
8. [Deployment & Hosting](#8-deployment--hosting)
9. [Quality, Testing & Tooling](#9-quality-testing--tooling)
10. [The Backend Seam & Migration Path](#10-the-backend-seam--migration-path)
11. [What We Deliberately Are Not Using](#11-what-we-deliberately-are-not-using)
12. [Risks & Honest Trade-offs](#12-risks--honest-trade-offs)

---

## 1. Guiding Principles

Every choice below is justified against the actual shape of this product, not generic best practice:

- **The job is visibility, not transactions.** The primary goal is to answer "who is on client X?" instantly. The app is read-heavy, computed client-side, with occasional edits. This argues against heavyweight server infrastructure.
- **The scale is small and known.** Under 50 people and their assignments. Data volume fits comfortably in the browser; no scaling pressure.
- **One trusted internal user group, no login (v1).** This removes auth, multi-tenancy, and access-control complexity from the critical path.
- **The data model is already correct.** The normalized two-array model (`people`, `assignments`) ports to any store. The stack must preserve that model, not fight it.
- **Don't build what isn't needed yet — but don't wall it off either.** Client-only now, with a clean seam so a backend can be added later without rewriting the UI.

---

## 2. Stack at a Glance

| Layer | Choice | One-line reason |
|-------|--------|-----------------|
| Language | **JavaScript** (plain) | No build step required; CDN delivery keeps setup to zero |
| UI framework | **React 18** (CDN) | Component model fits the view structure; loaded via unpkg |
| Build tool | **None** — single HTML file | Open in any browser; no npm, no compilation |
| Styling | **Tailwind CSS** (CDN) | Utility-first; no separate CSS file needed |
| Backend | **Supabase** (PostgreSQL 15) | Managed Postgres with auth, RLS, and realtime; free tier sufficient |
| Auth | **Supabase Auth** | Email/password login; session token attached to all API calls automatically |
| Persistence | **Supabase tables** via JS client | Data is shared across all browsers and users |
| Interop / backup | **CSV** | Import/export for migration and backup |
| CSV parsing | **PapaParse** (CDN) | Battle-tested RFC-4180 CSV handling |
| Hosting | **GitHub Pages** or any static host | Single HTML file; no server to run |

---

## 3. Language & Framework

### 3.1 TypeScript

The app-flow document defines exact entity shapes, enum sets, and an `allocation` field whose string-vs-number semantics are load-bearing. TypeScript turns those from prose contracts into compiler-enforced ones.

Define the core types once and import everywhere:

```typescript
type Team = "AI" | "ML" | "DE";
type PersonStatus = "Allocated" | "Partial" | "Free" | "Training" | "On Leave";
type ProjectStatus = "Active" | "On Hold" | "Completed";

interface Person {
  id: number;
  name: string;
  email: string;
  role: string;
  team: Team;
  manager: string;
  status: PersonStatus;
}

interface Assignment {
  id: number;
  personId: number;        // FK -> Person.id
  client: string;
  project: string;
  projectStatus: ProjectStatus;
  allocation: string;      // "" = unset, else "0".."100"
  startDate: string;       // ISO YYYY-MM-DD or ""
  endDate: string;         // ISO YYYY-MM-DD or ""
}
```

The union types make the enum constraints from the spec unrepresentable-if-wrong: an invalid `team` or `status` is a compile error, not a runtime validation miss.

### 3.2 React 18

Keep React — it matches the existing build and the view structure (dashboard, people, assignments, plus the planned projects and reports tabs) maps cleanly to components. The app-flow doc's "state at the root, derivations via `useMemo`, children are presentational" model is idiomatic React and should be retained as-is.

No state-management library is warranted (see §11). The two source-of-truth arrays plus `useMemo` projections are sufficient at this scale.

---

## 4. Build Tooling

### 4.1 Vite

Vite is the right build tool because the output is a static site and the stack is React + TS — exactly Vite's sweet spot. It gives a fast dev server with hot module replacement, a simple `vite build` that emits a static `dist/` folder, and zero-config TypeScript and JSX handling.

```
npm create vite@latest resource-manager -- --template react-ts
```

### 4.2 Package management

Use **npm** (ubiquitous, lockfile committed). Pin dependencies via `package-lock.json`. No monorepo tooling — this is a single app.

---

## 5. Data Persistence

### 5.1 Recommendation: IndexedDB, not raw key-value browser storage

The prototype uses a single JSON blob in `window.storage`. That is fine for a demo but has two real weaknesses for a tool managers depend on:

1. **Whole-dataset rewrites.** Every change re-serializes and rewrites the entire dataset. Fine at 50 records; wasteful and fragile as a pattern.
2. **Blob, not records.** There is no structured query; everything is "load all, filter in memory."

**IndexedDB** is the right answer for a browser-local app at this scale: it is built into every browser, stores structured records in object stores (one for `people`, one for `assignments`), supports indexed lookups (e.g. assignments by `personId`), and persists durably across sessions. The volume here is trivial for it.

Use a thin wrapper rather than raw IndexedDB APIs (which are verbose). Recommended: **idb** (a tiny promise-based wrapper) or **Dexie** (a slightly larger but ergonomic query layer). For this scale, `idb` is enough.

### 5.2 CSV as backup and bridge

CSV import/export stays exactly as the PRD specifies — it is the user-facing backup, the migration path off the old spreadsheet, and the escape hatch if storage is ever lost. Replace the hand-rolled parser with PapaParse (§6).

### 5.3 The honest limitation

Browser-local persistence means **data lives on one machine, in one browser profile**. For the primary user (a single resource manager), this is acceptable and is what the PRD's "no login, trusted internal" scope assumes. The moment a second manager needs the *same live data*, browser storage is no longer enough — that is the explicit trigger for the backend in §10. State this clearly to stakeholders so it is a known trade-off, not a surprise.

---

## 6. Recommended Libraries

You chose proven libraries over hand-rolling. Each below earns its place against a specific PRD requirement:

| Library | Solves | Why not hand-roll |
|---------|--------|-------------------|
| **PapaParse** | CSV import/export (M-3, M-4) | Edge cases (quoting, embedded newlines, encodings) are exactly where hand-rolled parsers break; this is solved territory |
| **Recharts** | Utilization-over-time chart (R-1) | Declarative React charts; far less effort than SVG-by-hand, and accessible/responsive out of the box |
| **date-fns** | Assignment date ranges, bucketing for utilization (A-3, R-1) | Date math (overlap, month buckets, comparisons) is error-prone by hand; tree-shakeable so you only ship what you use |
| **idb** | IndexedDB access (M-5) | Wraps a notoriously verbose API in promises; tiny footprint |
| **lucide-react** | Icons | Already in use; consistent and light |

Keep the dependency list short and each library justified. Avoid pulling in a large component framework (see §11).

---

## 7. Application Architecture

### 7.1 Layering

```
UI components (React)          ← presentational, receive props/callbacks
  ↑
Application state (root hooks) ← people[], assignments[], ephemeral UI state
  ↑
Derivations (useMemo)          ← metrics, clientProjects, freeResources, overAllocated, ...
  ↑
Data-access layer (repository) ← the seam: load/save/query, today backed by IndexedDB
  ↑
IndexedDB
```

### 7.2 The data-access layer (the seam)

This is the single most important architectural recommendation. All persistence goes through one module with a small, storage-agnostic interface — never call IndexedDB (or `fetch`) from components.

```typescript
interface ResourceRepository {
  loadAll(): Promise<{ people: Person[]; assignments: Assignment[] }>;
  savePeople(people: Person[]): Promise<void>;
  saveAssignments(assignments: Assignment[]): Promise<void>;
  // later, a backend implementation satisfies the same interface
}
```

Today there is one implementation (`IndexedDbRepository`). When a backend is added, an `ApiRepository` implements the same interface and the UI does not change. This is what makes "client-only now, backend later" real rather than aspirational.

### 7.3 Pure logic stays pure

The validators, CSV mapping, and derived-data calculations from the app-flow doc remain **pure functions** independent of React and of storage. This keeps them unit-testable in isolation (they already passed 25 tests in the prototype) and reusable if a backend later runs some of them server-side.

### 7.4 Preserve the invariants

The eight cross-cutting invariants in the app-flow doc (referential integrity, id uniqueness, status authority, load-before-save, validation gate, immutability, etc.) are stack-independent and must hold regardless of the storage choice. The repository layer is responsible for atomic, full-dataset consistency on write.

---

## 8. Deployment & Hosting

### 8.1 Static hosting

`vite build` produces a static `dist/` folder. Deploy it to any static host — **Netlify**, **Vercel**, or **GitHub Pages** are all appropriate. No server, no runtime, no scaling configuration.

| Host | Good fit when |
|------|---------------|
| Netlify / Vercel | Want push-to-deploy from Git, preview builds, a custom domain with zero ops |
| GitHub Pages | Repo already on GitHub and a plain static URL suffices |

### 8.2 What "deployed" means here

Because data is browser-local (§5.3), deploying the static site distributes the *application*, not the *data*. Each user's data lives in their own browser. This matches the single-primary-user assumption. CSV export is how a user moves their data between machines until a backend exists.

### 8.3 CI/CD

A minimal GitHub Actions workflow: on push, run typecheck + tests + build, then deploy on success. Nothing heavier is justified.

---

## 9. Quality, Testing & Tooling

| Concern | Tool | Scope |
|---------|------|-------|
| Unit tests | **Vitest** | Pure logic: validators, CSV mapping, derived-data calculators, date bucketing. This is where bugs live; cover it thoroughly |
| Component tests | **React Testing Library** | Add/edit/delete flows, validation surfacing, import confirm-before-replace |
| Types | **TypeScript** (`strict: true`) | Compile-time enforcement of entity shapes and enums |
| Lint/format | **ESLint** + **Prettier** | Consistency; catch common React/TS pitfalls |

Priority order for tests mirrors risk: the pure functions first (they encode all the validation and derivation rules), then the mutation flows (cascade delete, id allocation), then rendering.

---

## 10. The Backend Seam & Migration Path

Client-only is the right v1. This section defines exactly when and how that changes, so the decision is not deferred into vagueness.

### 10.1 The trigger

Add a backend when **any** of these becomes true:

- More than one person needs to read/edit the *same live data*.
- Data must survive independent of any one browser/machine.
- Per-user edit attribution or an audit log is required (the PRD lists this as future).
- Access control (view vs edit roles) is required.

Until then, a backend is cost without benefit.

### 10.2 The migration, when triggered

Because of the repository seam (§7.2), the migration is contained:

1. Stand up a lightweight backend exposing CRUD over `people` and `assignments`. A managed Postgres (e.g. Supabase) or a small Node service maps the two-table model directly — it is already normalized for this.
2. Implement `ApiRepository` against the same `ResourceRepository` interface.
3. Swap the repository instance. **UI, derivations, validators, and types are unchanged.**
4. Seed the backend from a CSV export of existing browser data.

The normalized model means the database schema is essentially the two interfaces in §3.1 — no remodeling.

---

## 11. What We Deliberately Are Not Using

Stating non-choices prevents scope creep and over-engineering:

- **No Redux / Zustand / MobX.** Two arrays at the root with `useMemo` projections are sufficient at this scale; a state library adds indirection with no payoff.
- **No backend or database server (v1).** See §1 and §10 — unjustified for one trusted user and read-heavy visibility.
- **No authentication system (v1).** The PRD scopes the audience as trusted/internal with no login.
- **No CSS/component megaframework.** The prototype's inline-style approach is fine; if a styling system is wanted, a lightweight one (CSS modules or Tailwind) is enough. Avoid heavy component kits.
- **No GraphQL.** Overkill for two entities and local data.
- **No SSR / Next.js.** There is no SEO or server-render need; a static SPA is simpler and matches the hosting choice.

---

## 12. Risks & Honest Trade-offs

| Risk / trade-off | Reality | Mitigation |
|------------------|---------|------------|
| Browser-local data is single-machine | Data does not roam; clearing browser data loses it | Frequent CSV export as backup; backend when multi-user is needed (§10) |
| No multi-user concurrency | Two people editing different browsers will diverge | This is out of scope for v1 by design; the trigger in §10.1 addresses it |
| IndexedDB is still client storage | Not a true database with server guarantees | Acceptable at this scale; repository seam makes the upgrade clean |
| Library dependencies add surface | Each dep is maintenance and supply-chain surface | Keep the list short (§6); each is justified against a requirement; pin via lockfile |
| Recharts/date-fns bundle size | Adds to the shipped JS | Tree-shaking + a tool of this scale means bundle size is a non-issue in practice |

### Bottom line

For an internal, read-heavy, under-50-people visibility tool with one trusted user group, the right stack is a **React + Vite + TypeScript static site, persisting to IndexedDB behind a repository seam, using proven libraries for the genuinely hard parts (CSV, dates, charts)** — with a clearly defined, low-cost path to a backend the day multi-user becomes a real requirement, and not a day sooner.
