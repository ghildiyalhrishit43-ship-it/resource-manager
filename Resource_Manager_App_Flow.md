# Resource Manager — App Data & State Flow

**Audience:** Claude Code (implementing agent)
**Source of truth:** `Resource_Manager_PRD.md` + existing `ResourceManagerPro.jsx`
**Architecture assumed:** React (single component tree, hooks) + `window.storage` key-value persistence. No backend.
**Purpose:** Define exactly how data is shaped, where it lives, what mutates it, what derives from it, and how it persists — so the app can be built or extended without ambiguity.

This document is a specification, not prose. Where the current `.jsx` already implements a behavior, it is marked **[built]**. Where the PRD requires it but it is not yet implemented, it is marked **[planned]**. Build planned items to the same rules as built ones.

---

## 1. State Topology

All application state lives in the root component (`ResourceManager`) and flows downward via props. There is no global store, no context, no reducer. State is held in `useState` hooks at the root and passed to presentational children.

### 1.1 Persistent state (survives reload)

Two arrays are the entire persistent dataset:

| State | Type | Owner | Persisted |
|-------|------|-------|-----------|
| `people` | `Person[]` | root | yes |
| `assignments` | `Assignment[]` | root | yes |

These two arrays are the **single source of truth**. Everything else is either ephemeral UI state or a pure derivation of these two arrays.

### 1.2 Ephemeral state (resets on reload)

| State | Type | Purpose |
|-------|------|---------|
| `loaded` | boolean | True once initial load from storage completes. Gates saving (see §4.2). |
| `saveError` | string \| null | Human-readable message when a save/import fails. Rendered in an error bar. |
| `tab` | `"dashboard" \| "people" \| "assignments"` | Active top-level view. Extend with `"projects"` and `"reports"` for planned views. |
| `query` | string | Free-text search for the People tab. |
| `teamFilter` | `"All" \| Team` | People tab team filter. |
| `statusFilter` | `"All" \| Status` | People tab status filter. |
| `editPerson` | `Person \| "new" \| null` | Controls the person modal. `null` = closed. |
| `editAssign` | `Assignment \| "new" \| null` | Controls the assignment modal. |
| `confirm` | `{ label, onYes } \| null` | Controls the confirmation modal (delete/reset/import). |

Ephemeral state is never written to storage. Reloading resets all of it to defaults.

---

## 2. Entity Shapes

These shapes are authoritative. Do not add, rename, or drop fields without updating this section.

### 2.1 Person

```
Person {
  id: number          // unique, assigned by nextId(); never reused
  name: string        // required, non-empty after trim
  email: string       // unique (case-insensitive) when present; may be "" 
  role: string        // free text, may be ""
  team: "AI" | "ML" | "DE"
  manager: string     // free text, may be ""
  status: "Allocated" | "Partial" | "Free" | "Training" | "On Leave"
}
```

### 2.2 Assignment

```
Assignment {
  id: number              // unique, assigned by nextId(); never reused
  personId: number        // FOREIGN KEY -> Person.id; must reference an existing person
  client: string          // free text, may be ""
  project: string         // required, non-empty after trim
  projectStatus: "Active" | "On Hold" | "Completed"
  allocation: string      // "" (unset) OR a stringified integer 0..100
  startDate: string       // [planned] ISO "YYYY-MM-DD" or "" if open
  endDate: string         // [planned] ISO "YYYY-MM-DD" or "" if ongoing
}
```

**Note on `allocation` type:** it is stored as a *string* (`""` for unset, otherwise the canonical `String(Number(x))`). This is deliberate — the form input is a string and an empty field must be distinguishable from `0`. All numeric logic must coerce with `Number()` and treat `""`/`null` as "no value", not as `0`, except where summing (where unset contributes nothing).

### 2.3 Enumerations (fixed lists — single definitions, reused everywhere)

```
STATUSES         = ["Allocated", "Partial", "Free", "Training", "On Leave"]
TEAMS            = ["AI", "ML", "DE"]
PROJECT_STATUSES = ["Active", "On Hold", "Completed"]
```

Validation, dropdowns, and import normalization all read these same constants. Never hardcode the values inline.

---

## 3. Persistence Layer

### 3.1 Storage envelope

The persisted value is a single JSON object under one key:

```
KEY = "rm:v2:state"
VALUE = {
  version: 2,            // SCHEMA_VERSION
  people: Person[],
  assignments: Assignment[]
}
```

### 3.2 Load flow **[built]**

On mount (root `useEffect`, runs once):

1. `await window.storage.get(KEY)`.
2. If a value exists, `JSON.parse` it.
3. Accept the parsed data **only if** `data.version === SCHEMA_VERSION` **and** `Array.isArray(data.people)` **and** `Array.isArray(data.assignments)`. Otherwise ignore it and keep the seed.
4. On any thrown error (no value, parse failure), silently fall through to the in-code seed data (`SEED_PEOPLE`, `SEED_ASSIGN`). First run is not an error.
5. In all cases, set `loaded = true` in a `finally` block.
6. Use an `alive` guard so a unmount mid-load does not set state on an unmounted tree.

**Edge case — schema mismatch:** if `version` is absent or not equal to 2, treat as no data and seed. This is the migration boundary: a future v3 must either bump `SCHEMA_VERSION` and migrate, or read-and-upgrade old envelopes before accepting them.

### 3.3 Save flow **[built]**

A root `useEffect` with dependencies `[people, assignments, loaded]`:

1. If `!loaded`, return immediately. **Saving before load completes would overwrite real data with the seed** — this guard is mandatory.
2. Debounce: `setTimeout` 300ms; clear the timeout on cleanup so rapid edits coalesce into one write.
3. Inside the timeout: `await window.storage.set(KEY, JSON.stringify({ version, people, assignments }))`.
4. On success, clear `saveError` (set to `null`).
5. On throw, set `saveError` to a message instructing the user to export a backup. Do **not** lose the in-memory state — it remains correct in React; only the write failed.

**Invariant:** storage is always written as the full envelope, never partially. Last write wins.

---

## 4. ID Allocation

`nextId(arr)` returns `max(arr.map(x => x.id)) + 1`, or `1` for an empty array. IDs are:

- Unique within their array.
- Never reused, even after deletion (avoids stale references resolving to a new record).
- Assigned only at creation; edits never change an id.

Person ids and assignment ids are independent sequences.

---

## 5. Mutation Flows

Every mutation follows the same shape: a handler at the root updates `people` and/or `assignments` immutably; the save effect (§3.3) then persists automatically. Children never mutate state directly — they invoke callbacks passed as props.

### 5.1 Create person **[built]**

- Trigger: People tab → "Add person" → modal opens with `editPerson = "new"`.
- On submit: run `validatePerson` (§6.1). If errors, render them inline and **do not** mutate.
- If valid: append `{ ...form, id: nextId(people) }` to `people`. Close modal.

### 5.2 Edit person **[built]**

- Trigger: People row → edit → modal opens with the person object.
- On submit: validate with `selfId = person.id` (so the person's own email/name does not count as a duplicate against itself).
- If valid: replace the matching record by id (`people.map(p => p.id === form.id ? form : p)`). Close modal.

### 5.3 Delete person — CASCADE **[built]**

- Trigger: People row → delete → confirmation modal.
- On confirm, in one logical step:
  1. Remove the person: `people.filter(p => p.id !== id)`.
  2. **Cascade:** remove all assignments where `assignment.personId === id`.
- This prevents orphaned assignments. There is no scenario where an assignment may outlive its person.

### 5.4 Create assignment **[built]**

- Trigger: Assignments tab → "Add assignment" → modal. Default `personId` = first person's id (or null if no people).
- On submit: run `validateAssignment` (§6.2). On valid, normalize then append:
  - `personId` coerced to `Number`.
  - `allocation` canonicalized: `"" → ""`, else `String(Number(form.allocation))`.
  - Append `{ ...clean, id: nextId(assignments) }`.

### 5.5 Edit assignment **[built]**

- Same as create but replaces by id, with `selfId = assignment.id` passed to the duplicate check.

### 5.6 Delete assignment **[built]**

- Trigger: Assignments row → delete → confirmation. Removes the single assignment by id. No cascade (assignments own no children).

### 5.7 Reset to seed **[built]**

- Trigger: header "Reset" → confirmation.
- On confirm: `setPeople(SEED_PEOPLE)`, `setAssignments(SEED_ASSIGN)`. The save effect persists the seed over the current data.

---

## 6. Validation Rules (exhaustive)

Validation is performed by **pure functions** that take the form plus the current arrays and return an errors object (`{}` = valid). The UI blocks submission iff the object has any keys. Validation never mutates state.

### 6.1 `validatePerson(form, people, selfId)`

| Field | Rule | Error when |
|-------|------|-----------|
| name | required | `trim(form.name)` is empty |
| email | format | `email` non-empty AND fails `^[^\s@]+@[^\s@]+\.[^\s@]+$` |
| email | uniqueness | another person (`p.id !== selfId`) has the same `normEmail(email)` |
| name | uniqueness fallback | `email` is empty AND another person (`p.id !== selfId`) with empty email shares the same case-insensitive name |
| team | enum | `form.team` not in `TEAMS` |
| status | enum | `form.status` not in `STATUSES` |

Notes:
- `normEmail(x) = trim(x).toLowerCase()`. Email comparison is always case-insensitive.
- The name-uniqueness fallback only applies when email is blank — email is the preferred identity key. Two people with blank emails cannot share a name; this is what prevents accidental identity merges seen in the source spreadsheet.
- `selfId` is `null` for create, the record's id for edit. This is what lets an edit keep its own email/name.

### 6.2 `validateAssignment(form, assignments, selfId)`

| Field | Rule | Error when |
|-------|------|-----------|
| personId | required | falsy (`null`/`undefined`/`0`) |
| project | required | `trim(form.project)` empty |
| allocation | range | non-empty AND (`!Number.isFinite(n)` OR `n < 0` OR `n > 100`) |
| project | duplicate | another assignment (`a.id !== selfId`) has same `personId` AND case-insensitive same `client` AND same `project` |

Notes:
- Duplicate detection compares `personId` exactly and `client`+`project` case-insensitively after trim. "CRIS"/"ICMS" equals "cris"/"icms".
- `client` may be empty; an empty client is still part of the duplicate key (two blank-client assignments to the same project for the same person collide).
- `allocation` of exactly `0` and exactly `100` are valid. Empty is valid (means "not specified").

### 6.3 Planned validation — date ranges **[planned]**

For `startDate`/`endDate` on assignments:

| Rule | Error when |
|------|-----------|
| format | a non-empty value is not a valid ISO `YYYY-MM-DD` |
| ordering | both present AND `endDate < startDate` |

Empty start = open-ended history start; empty end = currently ongoing. Neither being present is allowed (an assignment with no dates is treated as "active now, undated").

---

## 7. Derived Data (read-only projections)

All dashboard and view data is computed from `people` + `assignments` with `useMemo`. None of it is stored. If the source arrays are correct, every derivation is correct. Recompute on dependency change only.

### 7.1 `peopleById` **[built]**
`Map<id, Person>`. Used to resolve `assignment.personId` to a person. Dependency: `people`.

### 7.2 `metrics` **[built]**
Reads the **manual** `person.status` directly (never inferred from assignments).
- `counts`: total people, plus a count per status value.
- `teamMap`: per team (`AI`/`ML`/`DE`), a total and a per-status breakdown.

**Edge case:** a person whose `team` is not in `TEAMS` is still counted by creating a bucket on the fly. Do not drop unknown-team people from totals.

### 7.3 `clientProjects` **[built]**
Groups assignments by `client|||project` composite key. For each group: the client, project, projectStatus, the set of distinct person names (resolved via `peopleById`), and a `count` of distinct people. Sorted by client then project.

**Edge case:** an assignment whose `personId` no longer resolves (should never happen due to cascade, but defend anyway) contributes its project group but adds no name. This is the surface for D-2 ("who is on client X?").

### 7.4 `freeResources` **[built]**
People whose `status` is `Free`, `Training`, or `On Leave`. This is a person-level projection (status is manual), **not** derived from whether they have assignments.

**Deliberate consequence:** a person marked `Allocated` with zero assignments will NOT appear as free, and a person marked `Free` with assignments still appears here. Status is authoritative; the PRD chose this explicitly.

### 7.5 `overAllocated` **[built]**
Sum each person's assignment `allocation` (treating `""`/non-finite/≤0 as contributing nothing). Flag any person whose sum **strictly exceeds 100**. Resolve names via `peopleById`. Sort descending by total.

**Edge cases:**
- All allocations blank → empty result (no false positives). This is why the current seed shows no over-allocation.
- Exactly 100 → not flagged (100% is full, not over).
- A person with one assignment at 120 → flagged at 120.

### 7.6 `filteredPeople` **[built]**
People filtered by, in order: `teamFilter` (unless "All"), `statusFilter` (unless "All"), then case-insensitive substring match of `query` against name, role, manager, email. Empty query matches all.

### 7.7 `assignmentsByPerson` **[built]**
`Map<personId, Assignment[]>`. Used for per-person assignment counts and for the CSV export join. Dependency: `assignments`.

### 7.8 Project-centric view **[planned]**
Group assignments by `project` (or `client|||project`) and present each project with its staffed people, their roles/teams, allocation, and date range. This is the inverse projection of `assignmentsByPerson` — same source data, grouped by project instead of person. No new state; another `useMemo`.

### 7.9 Utilization over time **[planned]**
Input: assignments with `startDate`/`endDate`. For a chosen time axis (e.g. month buckets between a min and max date):
- For each bucket, an assignment is "active" if its `[startDate, endDate]` window overlaps the bucket (empty start = unbounded past; empty end = unbounded future).
- Utilization per bucket = count of distinct active people, or sum of active allocation %, depending on the report mode. Specify which when building; default to distinct-active-people count.
- Optional team filter narrows to people whose `team` matches.

**Edge cases:** an assignment with no dates counts as active in every bucket (undated = ongoing). A bucket with no active assignments is `0`, not missing — emit the zero so the time series is continuous.

---

## 8. CSV Import / Export Flow

### 8.1 Export **[built]**
One row per assignment; people with no assignments emit a single row with empty assignment columns. Columns: Employee Name, Email, Role, Team, Manager, Person Status, Client, Project, Project Status, Allocation %. **[planned]** add Start Date, End Date.
- Every field passes through `csvCell`: wrap in quotes and double interior quotes if the value contains a comma, quote, CR, or LF.
- Prepend a UTF-8 BOM (`\uFEFF`) so Excel reads encoding correctly.
- Trigger a client-side download via Blob + object URL; revoke the URL after.

### 8.2 Import **[built]**
1. Read the file as text (`FileReader`).
2. Parse with the RFC-4180-style `parseCsv` (handles quoted fields, escaped quotes, embedded newlines). Drop fully-empty rows.
3. Require ≥ 2 rows (header + at least one data row); else error.
4. Map headers case-insensitively, accepting aliases (e.g. "employee name" or "name"; "person status" or "status" or "activity status"). The Name column is mandatory; missing it is a hard error.
5. Rebuild entities from scratch:
   - Identity key per row = `normEmail(email)` or, if blank, lowercased name (mirrors §6.1 identity logic).
   - First time a key is seen → create a Person (id from an incrementing counter), defaulting team to `AI` and status to `Allocated` if the cell is not a valid enum value.
   - If the row has a client or project → create an Assignment linked to that person, with `projectStatus` defaulting to `Active` if invalid, and allocation parsed to canonical string or `""`.
6. Require ≥ 1 valid person; else error.
7. Do **not** apply immediately. Open the confirmation modal stating the counts ("Replace current data with N people and M assignments?"). Only on confirm do `setPeople`/`setAssignments`.
8. On any thrown error, set `saveError` with the reason; leave current data untouched.

**Invariant:** import is all-or-nothing and replaces the entire dataset. It never merges into existing data.

---

## 9. Cross-Cutting Invariants

These must hold after every mutation. Treat them as assertions to preserve.

1. **Referential integrity:** every `assignment.personId` resolves to an existing person. Enforced by cascade delete (§5.3) and by import building assignments only from created people.
2. **Id uniqueness:** no two records in the same array share an id; ids are never reused.
3. **Status authority:** dashboard status counts equal the tally of `person.status` labels — never recomputed from assignments.
4. **Allocation semantics:** `""` means unspecified and contributes `0` to sums but is not the number `0`.
5. **Persistence completeness:** what is in storage under `KEY` is always a full, valid envelope at `SCHEMA_VERSION`, or absent.
6. **Load-before-save:** no write occurs until the initial load has resolved (`loaded === true`).
7. **Validation gate:** no create/edit mutates state unless its validator returned `{}`.
8. **Immutability:** state arrays are replaced, never mutated in place (so React re-renders and `useMemo` recomputes).

---

## 10. Build Order (suggested for the implementer)

1. Constants + entity shapes (§2) and seed data.
2. Pure helpers: `trim`, `normEmail`, `csvCell`, `parseCsv`, `validatePerson`, `validateAssignment`. Unit-test these in isolation.
3. Persistence load/save effects with the `loaded` gate (§3).
4. Mutation handlers (§5) with cascade and id allocation.
5. Derived `useMemo` projections (§7.1–7.7) **[built]**.
6. Views: dashboard, people, assignments + their modals; wire validation errors inline.
7. CSV export then import with the confirm-before-replace step (§8).
8. **[planned]** add `startDate`/`endDate` to the assignment shape, modal, validation (§6.3), and export columns.
9. **[planned]** project-centric view (§7.8) and utilization-over-time report (§7.9) as new tabs.

Each planned item is additive: it introduces no change to the two-array source-of-truth model, only new derivations and two new optional fields. Build them without refactoring the core.
