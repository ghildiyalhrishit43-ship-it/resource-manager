# Resource Manager — Implementation Plan

**Audience:** Claude Code (implementing agent) and the project owner
**Purpose:** Sequence the full build — from the current prototype to the production backend phase — into ordered, verifiable work, grounded in the existing document set.
**Inputs:** `Resource_Manager_PRD.md`, `Resource_Manager_App_Flow.md`, `Resource_Manager_Tech_Stack.md`, `Resource_Manager_Backend_Schema.md`, `Resource_Manager_Content_Guidelines.md`, existing `ResourceManagerPro.jsx`.
**Assumptions stated inline.** Where this plan assumes something not fixed by the inputs, it is marked **[assumption]** and can be changed.

This plan is organized into three phases that match the architecture the documents already describe: a client-only foundation, the planned client features, and the multi-user backend. Each phase ends in a usable, verifiable state. Build in order; do not start a phase before its predecessor's exit criteria are met.

---

## Contents

1. [Phasing Overview](#1-phasing-overview)
2. [Phase 0 — Foundation (Client-Only, Production-Grade)](#2-phase-0--foundation-client-only-production-grade)
3. [Phase 1 — Planned Client Features](#3-phase-1--planned-client-features)
4. [Phase 2 — Backend (Supabase, Auth, Audit)](#4-phase-2--backend-supabase-auth-audit)
5. [Cross-Phase Workstreams](#5-cross-phase-workstreams)
6. [Testing Strategy](#6-testing-strategy)
7. [Dependencies & Sequencing Rules](#7-dependencies--sequencing-rules)
8. [Risks & Mitigations](#8-risks--mitigations)
9. [Definition of Done (per phase)](#9-definition-of-done-per-phase)
10. [Task Checklist](#10-task-checklist)

---

## 1. Phasing Overview

| Phase | Goal | Trigger to start | Outcome |
|-------|------|------------------|---------|
| **0 — Foundation** | Rebuild the prototype properly: React + Vite + TypeScript, IndexedDB behind the repository seam, proven libraries | Now | A production-grade single-user tool that meets all v1 `[built]` requirements |
| **1 — Planned features** | Add date-range history, project-centric view, utilization-over-time | Phase 0 exit criteria met | All PRD v1 functional requirements satisfied, including `[planned]` ones |
| **2 — Backend** | Supabase schema, auth, audit log, migration; swap repository | Multi-user need is real (the tech-stack trigger) | Multi-user, attributed, durable data |

The dividing line between Phase 1 and Phase 2 is the tech-stack document's explicit trigger: a backend is built only when more than one person needs the same live data, attribution is required, or data must outlive a single browser. Phases 0 and 1 deliver a complete, correct single-user product; Phase 2 is additive and changes nothing above the repository layer.

---

## 2. Phase 0 — Foundation (Client-Only, Production-Grade)

Rebuild the existing prototype on the recommended stack, preserving the logic that already passed tests. This phase implements every `[built]` behavior from the app-flow document and every Phase-0-eligible PRD requirement.

### 2.1 Project setup
- Scaffold with `npm create vite@latest resource-manager -- --template react-ts`. **[ref: tech-stack §4]**
- Configure `tsconfig` with `strict: true`. Add ESLint + Prettier.
- Add dependencies: `idb`, `papaparse`, `lucide-react`. (Defer `recharts` and `date-fns` to Phase 1 — not needed yet.) **[ref: tech-stack §6]**

### 2.2 Types & constants
- Define `Person`, `Assignment`, and the union types `Team`, `PersonStatus`, `ProjectStatus`. **[ref: tech-stack §3.1, app-flow §2]**
- Define the `STATUSES`, `TEAMS`, `PROJECT_STATUSES` constants once; reuse everywhere. **[ref: app-flow §2.3]**

### 2.3 Pure logic (test-first)
Port and unit-test the pure functions before any UI: `trim`, `normEmail`, `csvCell`, `validatePerson`, `validateAssignment`, and the derivation calculators (`metrics`, `clientProjects`, `freeResources`, `overAllocated`, `filteredPeople`). **[ref: app-flow §6, §7]**
- Replace the hand-rolled CSV parser with PapaParse; keep the same header-mapping and identity logic. **[ref: tech-stack §6, app-flow §8]**

### 2.4 Data-access layer (the seam)
- Define the `ResourceRepository` interface. **[ref: tech-stack §7.2]**
- Implement `IndexedDbRepository` using `idb`: object stores for `people` and `assignments`. **[ref: tech-stack §5.1]**
- Implement load-all and save flows with the **load-before-save guard** and visible save-error surface. **[ref: app-flow §3.2, §3.3]**

### 2.5 State & mutations
- Root component holds `people`, `assignments`, and ephemeral UI state. **[ref: app-flow §1]**
- Implement create/edit/delete for people and assignments, with **cascade delete** and database-agnostic id allocation (still client-side `nextId` in this phase — single user, safe). **[ref: app-flow §5]**
- Wire validators as the submit gate; surface field errors inline. **[ref: app-flow §6]**

### 2.6 Views
- Dashboard: KPI counts, client → project → people table, team-wise breakdown, free list, over-allocation flag. **[satisfies D-1..D-4, D-6]**
- People tab: searchable/filterable table, add/edit/delete modals. **[satisfies P-1..P-5, M-1, M-2]**
- Assignments tab: searchable table, add/edit/delete modals. **[satisfies A-1, A-2, A-4, A-5]**
- Styling: keep the prototype's clean visual language; a lightweight styling system is optional. **[ref: tech-stack §11]**

### 2.7 CSV import/export
- Export (one row per assignment; people without assignments emit one row). **[satisfies M-4]**
- Import with confirm-before-replace and full validation. **[satisfies M-3]**

### 2.8 Persistence & reset
- Auto-persist via the repository; reset-to-seed. **[satisfies M-5, M-6]**

---

## 3. Phase 1 — Planned Client Features

These are the `[planned]` items in the app-flow document. Each is additive: it introduces no change to the two-array source-of-truth model, only new fields and new derivations. **[ref: app-flow §10]**

### 3.1 Assignment date ranges
- Add `startDate`, `endDate` to the `Assignment` type, the assignment modal, and CSV export columns. **[satisfies A-3]**
- Add the date validation rules (ISO format; `endDate >= startDate`). **[ref: app-flow §6.3]**
- Add `date-fns` for date handling. **[ref: tech-stack §6]**

### 3.2 Project-centric view
- New tab. Group assignments by project (or client + project); show staffed people with role, team, allocation, and date range. The inverse projection of `assignmentsByPerson`. **[satisfies D-5, ref: app-flow §7.8]**

### 3.3 Utilization-over-time report
- New tab. Bucket assignments by month over their date ranges; emit a continuous time series (zero buckets included). **[satisfies R-1, R-2, ref: app-flow §7.9]**
- **[assumption]** Default metric = distinct active people per bucket (the open question flagged in the app-flow doc). Confirm or switch to summed allocation %.
- Render with `recharts`; support team and date-range filters. **[ref: tech-stack §6]**
- Allow exporting the report data. **[satisfies R-3]**

---

## 4. Phase 2 — Backend (Supabase, Auth, Audit)

Build only when the trigger is met. Additive above the repository seam: UI, derivations, and validators are unchanged. **[ref: tech-stack §10, backend-schema]**

### 4.1 Database
- Apply the full DDL: enums, `people`, `assignments`, `audit_log`, indexes, constraints. **[ref: backend-schema §13]**
- Confirm constraints enforce the app-flow rules at the database level (unique email, duplicate-link prevention, allocation range, date order, cascade). **[ref: backend-schema §8]**

### 4.2 Identity change
- Switch primary keys to database-generated `bigint identity`; the repository stops sending ids on insert and reads them back. **[ref: backend-schema §7]** This is the one behavioral change from the client model and must be done deliberately.

### 4.3 Auth
- Enable Supabase Auth; require a logged-in user for all data access. Managed people remain separate from login accounts. **[ref: backend-schema §1, §9]**

### 4.4 Audit & RLS
- Apply the `set_updated_at` and `write_audit` triggers and the RLS policies (authenticated read/write on data; audit read-only). **[ref: backend-schema §9, §10]**

### 4.5 ApiRepository
- Implement `ApiRepository` against the same `ResourceRepository` interface, handling camelCase ↔ snake_case and `"" ↔ NULL` mapping. **[ref: backend-schema §14]**
- Swap the repository instance. No change above the seam.

### 4.6 Migration
- Export browser data to CSV; insert people (capture new ids), then assignments (remap `personId`). **[ref: backend-schema §12]**
- **[assumption]** Record the migration batch in the audit log (the open question flagged in the backend-schema doc). Confirm or run silently.

---

## 5. Cross-Phase Workstreams

These run continuously, not as discrete steps.

- **Documentation.** Keep the document set current as the build progresses; write any new docs to the content guidelines. **[ref: content-guidelines]**
- **Terminology discipline.** Code identifiers and UI strings use the locked vocabulary (person, assignment, status, client, project). **[ref: content-guidelines §8]**
- **Invariant preservation.** The eight cross-cutting invariants must hold after every change in every phase. **[ref: app-flow §9]**
- **Type safety.** `strict` TypeScript throughout; entity shapes are the contract.

---

## 6. Testing Strategy

Priority order mirrors where risk lives. **[ref: tech-stack §9]**

| Layer | Tool | Coverage focus |
|-------|------|----------------|
| Pure logic | Vitest | Validators, CSV mapping, all derivation calculators, date bucketing. Highest priority — this is where bugs live |
| Mutations | Vitest | Cascade delete, id allocation, immutability |
| Components | React Testing Library | Add/edit/delete flows, inline validation, import confirm-before-replace |
| Database (Phase 2) | SQL tests | Each constraint rejects bad data; cascade fires audit rows; RLS denies anonymous access |

Rule: the pure functions are ported test-first in Phase 0 (they already passed 25 tests in the prototype). No view is considered done until its underlying derivation is tested.

---

## 7. Dependencies & Sequencing Rules

1. Types and constants precede everything.
2. Pure logic precedes the UI that uses it.
3. The repository seam precedes any persistence wiring.
4. Phase 0 exit criteria precede Phase 1.
5. The Phase 2 backend trigger (multi-user need) precedes Phase 2; do not build it speculatively. **[ref: tech-stack §10.1]**
6. Within Phase 2, schema and auth precede the `ApiRepository`, which precedes migration.

---

## 8. Risks & Mitigations

| Risk | Phase | Mitigation |
|------|-------|------------|
| Logic regressions during the port | 0 | Port pure functions test-first; reuse the prototype's passing tests |
| Browser-local data lost (cleared storage) | 0–1 | Frequent CSV export as backup; this is the known single-machine limitation |
| Client `nextId` carried into multi-user | 2 | Explicit identity switch in §4.2; repository stops assigning ids |
| Client and database validation diverge | 2 | Database is the authority; keep client validators in sync for UX only **[ref: backend-schema §8]** |
| Building the backend too early | 1→2 | Honor the trigger; a backend without multi-user need is cost without benefit |
| Utilization metric ambiguity | 1 | Resolve the `[assumption]` before building the report |

---

## 9. Definition of Done (per phase)

**Phase 0 done when:** a single user can add/edit/delete people and assignments with full validation; the dashboard answers "who is on client X?" correctly; data persists across reloads via IndexedDB; CSV import/export works; all `[built]` requirements and pure-logic tests pass.

**Phase 1 done when:** assignment date ranges are captured and validated; the project-centric view and utilization-over-time report work and are tested; every PRD v1 functional requirement (including `[planned]`) is satisfied.

**Phase 2 done when:** the schema, auth, audit triggers, and RLS are applied and tested; the `ApiRepository` passes the same interface contract; existing data is migrated; every data change is attributed in the audit log; nothing above the repository seam changed.

---

## 10. Task Checklist

**Phase 0 — Complete ✓**
- [x] React 18 via CDN (plain JS, no build step); Tailwind CSS via CDN
- [x] Entity shapes and shared constants (STATUSES = Allocated, Free; TEAMS; PROJECT_STATUSES)
- [x] Pure logic: validators, CSV helpers, derivations
- [x] People CRUD with validation and cascade delete
- [x] Assignment CRUD with validation (including date-range fields)
- [x] Dashboard, People, Assignments views
- [x] CSV export + import with confirm-before-replace
- [x] Descriptive load-error screen with troubleshooting hints

**Phase 1 — Partially complete ✓**
- [x] `startDate`/`endDate` on assignments + validation + export columns
- [x] Project-centric view (grouped by client, expandable per project)
- [ ] Utilization-over-time report — deferred (removed from v1 scope)

**Phase 2 — Complete ✓**
- [x] Full DDL applied: enums, tables, indexes, constraints, triggers, RLS (`supabase_setup.sql`)
- [x] Database-generated ids; `ApiRepository` handles field mapping (camelCase ↔ snake_case, `"" ↔ NULL`)
- [x] Supabase Auth — email/password login required
- [x] `updated_at` trigger and `write_audit` trigger; RLS policies (authenticated read/write)
- [x] Setup screen (first-run URL + anon key entry, stored in localStorage)
- [x] Descriptive error screen on data-load failure with retry and troubleshooting hints

**Still to do**
- [ ] Role-based permissions (admin vs viewer)
- [ ] Notifications when capacity frees up
- [ ] Bulk edit / multi-assign
- [ ] Utilization-over-time report
