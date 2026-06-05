# Resource Manager — Backend Schema

**Audience:** Claude Code (implementing agent) and database engineers
**Target:** Supabase (PostgreSQL 15+)
**Inputs:** `Resource_Manager_PRD.md`, `Resource_Manager_App_Flow.md`, `Resource_Manager_Tech_Stack.md`
**Phase:** This is the backend phase the tech-stack document defers to — triggered by multi-user need. It assumes authenticated login.

This document defines the database schema, constraints, security, and the audit mechanism. It is the server-side counterpart to the client `ResourceRepository` interface in the tech-stack document: an `ApiRepository` implemented against this schema satisfies the same contract, so the UI, derivations, and validators are unchanged.

---

## Contents

1. [Scope & Decisions](#1-scope--decisions)
2. [Schema Overview](#2-schema-overview)
3. [Enumerated Types](#3-enumerated-types)
4. [Table: people](#4-table-people)
5. [Table: assignments](#5-table-assignments)
6. [Table: audit_log](#6-table-audit_log)
7. [Identity & Keys](#7-identity--keys)
8. [Constraints & Data Integrity](#8-constraints--data-integrity)
9. [Authentication & Authorization (RLS)](#9-authentication--authorization-rls)
10. [Audit Trigger Mechanism](#10-audit-trigger-mechanism)
11. [Derived Reads (Views)](#11-derived-reads-views)
12. [Migration from Client Storage](#12-migration-from-client-storage)
13. [Full DDL](#13-full-ddl)
14. [Mapping to the App-Flow Model](#14-mapping-to-the-app-flow-model)

---

## 1. Scope & Decisions

These decisions are fixed for this schema. Each traces to a confirmed requirement.

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Database | Supabase / PostgreSQL | Tech-stack recommendation; provides auth, API, and RLS out of the box |
| Users & login | Yes, multi-user with auth | The trigger for having a backend at all; also what makes audit attribution possible |
| Audit | Full audit log (who changed what, when) | Confirmed requirement; the PRD's deferred history/attribution item |
| Clients & projects | Text fields on `assignments` | Match the current model; not promoted to their own tables in this phase |
| Authorization | Any authenticated user may read and write everything | Confirmed; keeps RLS simple for a trusted internal group |
| Managed people vs login users | Separate | A manager logs in to maintain a roster; the people on the roster do not log in |
| Keys | Database-generated `bigint identity` | Client-assigned `nextId()` is unsafe under concurrent inserts (see §7) |
| Date-range history | Included (`start_date`, `end_date`) | This is the full backend build; the app-flow doc marks these planned |

---

## 2. Schema Overview

Three tables in the `public` schema:

- **people** — one row per managed person (the roster). Not login accounts.
- **assignments** — links a person to a client + project, with status, allocation, and date range.
- **audit_log** — append-only record of every insert/update/delete on the two data tables, attributed to the authenticated user who made the change.

Login accounts live in Supabase's built-in `auth.users` table; this schema references it but does not redefine it.

Relationships:
- `assignments.person_id` → `people.id` (foreign key, `on delete cascade`).
- `audit_log.actor` → `auth.users.id` (who made the change).
- `people` are intentionally **not** linked to `auth.users` (decision §1).

---

## 3. Enumerated Types

The fixed lists from the app-flow doc become native Postgres enums, so invalid values are impossible at the database level (the server-side equivalent of the TypeScript union types).

```sql
create type team           as enum ('AI', 'ML', 'DE');
create type person_status  as enum ('Allocated', 'Partial', 'Free', 'Training', 'On Leave');
create type project_status as enum ('Active', 'On Hold', 'Completed');
```

Note: adding a value later requires `alter type ... add value`, which mirrors editing the `STATUSES`/`TEAMS` constants on the client. Keep the two in sync.

---

## 4. Table: people

One row per managed person. Mirrors the `Person` shape, with database-managed identity and timestamps added.

| Column | Type | Constraints | Notes |
|--------|------|-------------|-------|
| id | bigint | PK, generated always as identity | Database-assigned; never client-assigned |
| name | text | not null, check (length(btrim(name)) > 0) | Required, non-empty after trim |
| email | citext | unique (where not empty) | Case-insensitive uniqueness; may be empty |
| role | text | not null default '' | Free text |
| team | team (enum) | not null | AI / ML / DE |
| manager | text | not null default '' | Free text |
| status | person_status | not null | Manual label; authoritative for reporting |
| created_at | timestamptz | not null default now() | |
| updated_at | timestamptz | not null default now() | Maintained by trigger |

Notes:
- **email uses `citext`** (case-insensitive text) so the uniqueness rule from `validatePerson` (`normEmail`) is enforced by the database, not just the client. Requires `create extension citext`.
- The unique constraint must allow multiple empty emails (people without an email). Implemented as a **partial unique index** on `lower(email)` where `email <> ''` (see §13). This reproduces the app-flow rule: blank email is allowed and not deduplicated, and the name-fallback uniqueness is enforced separately.

---

## 5. Table: assignments

Links a person to a client and project. Clients and projects remain text (decision §1).

| Column | Type | Constraints | Notes |
|--------|------|-------------|-------|
| id | bigint | PK, generated always as identity | Database-assigned |
| person_id | bigint | not null, FK → people(id) on delete cascade | Cascade preserves the app-flow integrity invariant |
| client | text | not null default '' | Free text; may be empty |
| project | text | not null, check (length(btrim(project)) > 0) | Required, non-empty after trim |
| project_status | project_status | not null default 'Active' | |
| allocation | smallint | null, check (allocation between 0 and 100) | NULL = unset; 0–100 otherwise |
| start_date | date | null | Empty = open-ended start |
| end_date | date | null, check (end_date is null or start_date is null or end_date >= start_date) | Empty = ongoing |
| created_at | timestamptz | not null default now() | |
| updated_at | timestamptz | not null default now() | Maintained by trigger |

Notes:
- **`allocation` is `smallint NULL`, not text.** The client stored it as a string only to distinguish "unset" from `0` in a form input. The database has a real NULL for that, so it should use it. The `ApiRepository` maps `"" ↔ NULL` and otherwise `Number(x)`. This is a deliberate, documented divergence from the client field type.
- **Duplicate prevention** (the app-flow `validateAssignment` rule: same person + client + project) is enforced by a unique index on `(person_id, lower(btrim(client)), lower(btrim(project)))` — case-insensitive, trimmed — so duplicates are rejected by the database even under concurrency (see §13).
- The `end_date >= start_date` check encodes the planned date-range validation rule from the app-flow doc.

---

## 6. Table: audit_log

Append-only history of every change to `people` and `assignments`. Never updated or deleted by the application.

| Column | Type | Constraints | Notes |
|--------|------|-------------|-------|
| id | bigint | PK, generated always as identity | |
| table_name | text | not null | 'people' or 'assignments' |
| row_id | bigint | not null | The id of the affected row |
| action | text | not null, check (action in ('INSERT','UPDATE','DELETE')) | |
| actor | uuid | null, FK → auth.users(id) | Who made the change; NULL if no auth context |
| changed_at | timestamptz | not null default now() | When |
| old_data | jsonb | null | Row before the change (null for INSERT) |
| new_data | jsonb | null | Row after the change (null for DELETE) |

Notes:
- Storing full `old_data`/`new_data` as `jsonb` answers "who changed what, when" completely — the exact before/after is reconstructable, and the diff is computable on read.
- `actor` is captured from `auth.uid()` at write time inside the trigger (§10).
- The table is written **only** by triggers, never directly by the application. RLS makes it read-only to clients (§9).

---

## 7. Identity & Keys

**The single most important change from the client model.** The client uses `nextId(arr) = max(ids) + 1`, assigned in the browser. That is correct for a single-user in-memory array but **unsafe in a multi-user database**: two concurrent inserts would compute the same next id and collide.

Rules for the backend:
- All primary keys are `bigint generated always as identity` — the database assigns them atomically.
- The `ApiRepository` **must not** send an `id` on insert; it reads back the database-assigned id from the `returning` clause.
- Existing client ids are discarded on migration (§12); foreign keys are re-mapped to the new database ids.
- Ids are never reused (Postgres identity sequences do not reuse), preserving the app-flow "ids never reused" invariant.

---

## 8. Constraints & Data Integrity

The app-flow document lists validation rules and cross-cutting invariants. Each that can be enforced in the database is, so integrity does not depend on the client behaving:

| App-flow rule | Database enforcement |
|---------------|----------------------|
| name required | `check (length(btrim(name)) > 0)` |
| email valid format | `check` against a regex on non-empty email (see §13) |
| email unique (case-insensitive) | partial unique index on `lower(email)` where non-empty + `citext` |
| project required | `check (length(btrim(project)) > 0)` |
| allocation 0–100 | `check (allocation between 0 and 100)` |
| no duplicate person+client+project | unique index on `(person_id, lower(btrim(client)), lower(btrim(project)))` |
| end_date ≥ start_date | `check` on `assignments` |
| referential integrity (assignment → person) | FK with `on delete cascade` |
| enum values only | native enum types |

The client validators (`validatePerson`, `validateAssignment`) remain valuable for instant user feedback, but the database is now the **authority**. The two must agree; where they could differ, the database wins.

---

## 9. Authentication & Authorization (RLS)

### 9.1 Authentication
Handled by Supabase Auth (`auth.users`). The application requires a logged-in user for all data access. People records are separate from auth users (decision §1).

### 9.2 Row-Level Security
RLS is **enabled** on all three tables. The policy is intentionally simple per the confirmed decision: any authenticated user may do anything to data; the audit log is read-only.

| Table | Select | Insert / Update / Delete |
|-------|--------|--------------------------|
| people | authenticated | authenticated |
| assignments | authenticated | authenticated |
| audit_log | authenticated | none (writes only via trigger) |

"authenticated" means `auth.role() = 'authenticated'` (a valid logged-in session). Anonymous access is denied on every table. This is deliberately coarse; finer roles (admin/editor/viewer) are a future change isolated to these policies and do not affect table structure.

---

## 10. Audit Trigger Mechanism

Auditing is done with a single trigger function attached to both data tables, so the application cannot forget to log a change — every write is captured automatically.

Behavior:
- `AFTER INSERT` → log `action='INSERT'`, `new_data` = the new row, `old_data` = null.
- `AFTER UPDATE` → log `action='UPDATE'`, both `old_data` and `new_data`.
- `AFTER DELETE` → log `action='DELETE'`, `old_data` = the deleted row, `new_data` = null.
- `actor` = `auth.uid()` captured at the moment of the write.
- `updated_at` is set to `now()` by a separate `BEFORE UPDATE` trigger on the data tables.

Cascade deletes (removing a person) fire the trigger for each deleted assignment as well, so the cascade is fully recorded. The DDL for the trigger function is in §13.

---

## 11. Derived Reads (Views)

The dashboard projections in the app-flow doc (`metrics`, `clientProjects`, `freeResources`, `overAllocated`) are pure functions of the two tables. They can stay client-side (the `ApiRepository` returns the raw rows and the existing `useMemo` derivations run unchanged) — this is the simplest path and keeps one source of truth for the logic.

Optionally, two read-only views can offload common aggregations to the database:

- `v_client_project_people` — assignments grouped by `client, project` with an array of person names and a distinct count (serves D-2, "who is on client X?").
- `v_over_allocated` — person_id and summed allocation where the sum exceeds 100 (serves D-6).

Views are a performance/convenience option only; they must produce results identical to the client derivations. If they ever diverge, the client logic is canonical. DDL is omitted here as optional; build only if a measured need appears (this scale rarely needs it).

---

## 12. Migration from Client Storage

To move existing browser data (the `rm:v2:state` envelope) into the backend:

1. Export current data via the app's CSV export (the tech-stack-designated bridge).
2. Insert `people` first, **without** their client-side ids; capture the database-assigned ids, keyed by email (or name when email is blank) to match the client identity rule.
3. Insert `assignments`, resolving each old `personId` to the new database `people.id` via that key map.
4. Discard all old client ids once foreign keys are remapped.
5. The initial bulk load may run with auditing suppressed or will simply record a batch of INSERTs by the migrating user — decide per preference; recording them is the safer default.

This is the inverse of the tech-stack migration note and confirms the normalized model ports with no remodeling.

---

## 13. Full DDL

```sql
-- Extensions
create extension if not exists citext;

-- Enums
create type team           as enum ('AI', 'ML', 'DE');
create type person_status  as enum ('Allocated', 'Partial', 'Free', 'Training', 'On Leave');
create type project_status as enum ('Active', 'On Hold', 'Completed');

-- People
create table public.people (
  id         bigint generated always as identity primary key,
  name       text not null check (length(btrim(name)) > 0),
  email      citext not null default '',
  role       text not null default '',
  team       team not null,
  manager    text not null default '',
  status     person_status not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Case-insensitive unique email, but allow many blank emails
create unique index people_email_unique
  on public.people (lower(email))
  where email <> '';

-- Email format check on non-empty values
alter table public.people
  add constraint people_email_format
  check (email = '' or email ~* '^[^\s@]+@[^\s@]+\.[^\s@]+$');

-- Assignments
create table public.assignments (
  id             bigint generated always as identity primary key,
  person_id      bigint not null references public.people(id) on delete cascade,
  client         text not null default '',
  project        text not null check (length(btrim(project)) > 0),
  project_status project_status not null default 'Active',
  allocation     smallint check (allocation between 0 and 100),
  start_date     date,
  end_date       date,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint assignments_date_order
    check (end_date is null or start_date is null or end_date >= start_date)
);

-- No duplicate person + client + project (case-insensitive, trimmed)
create unique index assignments_unique_link
  on public.assignments (person_id, lower(btrim(client)), lower(btrim(project)));

create index assignments_person_id_idx on public.assignments (person_id);

-- Audit log
create table public.audit_log (
  id         bigint generated always as identity primary key,
  table_name text not null,
  row_id     bigint not null,
  action     text not null check (action in ('INSERT','UPDATE','DELETE')),
  actor      uuid references auth.users(id),
  changed_at timestamptz not null default now(),
  old_data   jsonb,
  new_data   jsonb
);

create index audit_log_table_row_idx on public.audit_log (table_name, row_id);

-- updated_at maintenance
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger people_set_updated_at
  before update on public.people
  for each row execute function public.set_updated_at();

create trigger assignments_set_updated_at
  before update on public.assignments
  for each row execute function public.set_updated_at();

-- Audit trigger function
create or replace function public.write_audit()
returns trigger language plpgsql security definer as $$
declare
  v_actor uuid := auth.uid();
begin
  if (tg_op = 'INSERT') then
    insert into public.audit_log(table_name, row_id, action, actor, new_data)
    values (tg_table_name, new.id, 'INSERT', v_actor, to_jsonb(new));
    return new;
  elsif (tg_op = 'UPDATE') then
    insert into public.audit_log(table_name, row_id, action, actor, old_data, new_data)
    values (tg_table_name, new.id, 'UPDATE', v_actor, to_jsonb(old), to_jsonb(new));
    return new;
  elsif (tg_op = 'DELETE') then
    insert into public.audit_log(table_name, row_id, action, actor, old_data)
    values (tg_table_name, old.id, 'DELETE', v_actor, to_jsonb(old));
    return old;
  end if;
  return null;
end $$;

create trigger people_audit
  after insert or update or delete on public.people
  for each row execute function public.write_audit();

create trigger assignments_audit
  after insert or update or delete on public.assignments
  for each row execute function public.write_audit();

-- Row-Level Security
alter table public.people     enable row level security;
alter table public.assignments enable row level security;
alter table public.audit_log  enable row level security;

-- Any authenticated user may read/write data
create policy people_all on public.people
  for all to authenticated using (true) with check (true);

create policy assignments_all on public.assignments
  for all to authenticated using (true) with check (true);

-- Audit log: read-only to clients (writes happen via trigger, security definer)
create policy audit_read on public.audit_log
  for select to authenticated using (true);
```

---

## 14. Mapping to the App-Flow Model

For the implementer wiring the `ApiRepository`, the field-level correspondence between the client model and this schema:

| Client (`Person` / `Assignment`) | Database column | Transform |
|-----------------------------------|-----------------|-----------|
| `id: number` | `id bigint` | Database-assigned; do not send on insert |
| `personId: number` | `person_id bigint` | snake_case rename |
| `allocation: string` ("" or "0".."100") | `allocation smallint` (NULL or 0–100) | `"" ↔ NULL`; else `Number(x)` |
| `projectStatus` | `project_status` | snake_case rename |
| `startDate` / `endDate` ("" or ISO) | `start_date` / `end_date` (NULL or date) | `"" ↔ NULL` |
| all other string fields | same name, snake_case | direct |

The repository is responsible for camelCase ↔ snake_case mapping and the `"" ↔ NULL` conversions, so the rest of the client code keeps using the exact shapes in the app-flow document. Nothing above the repository layer changes.
