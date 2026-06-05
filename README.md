# Resource Manager

An internal web tool for **ThoughtSol** resource and delivery managers to see, at a glance, who is working on which client and project — replacing a manually maintained Excel workbook.

> **Primary goal:** answer *"who is on client X?"* instantly and correctly, from a live, shared dataset.

---

## What it does

- **People** — one record per person (name, email, role, team, reporting manager, status). Edit in one place; never drifts out of sync.
- **Assignments** — link a person to a client + project with status, allocation %, and start/end dates.
- **Dashboard** — headline counts, a client → project → people map, team-wise breakdown, and a free-capacity list.
- **Projects view** — see every project and who is staffed on it, grouped by client.
- **Search & filter** — across people, clients, and projects; filter by team and status.
- **CSV import / export** — interoperable with the existing spreadsheet during transition.
- **Supabase backend** — data lives in a shared Postgres database; every change is attributed in an audit log.

---

## Tech stack

| Layer | Choice |
|-------|--------|
| Frontend | React 18 (loaded via CDN — no build step) |
| Styling | Tailwind CSS (CDN) |
| CSV parsing | PapaParse (CDN) |
| Database | Supabase (PostgreSQL 15) |
| Auth | Supabase Auth (email + password) |
| Audit | Postgres triggers → `audit_log` table |
| Delivery | Single HTML file — open in any browser |

---

## Setup

### 1. Create a Supabase project

Sign up at [supabase.com](https://supabase.com) and create a new project (free tier works).

### 2. Run the database setup

In your Supabase project → **SQL Editor** → paste the contents of [`supabase_setup.sql`](supabase_setup.sql) and click **Run**.

This creates:
- `people` and `assignments` tables with all constraints
- `audit_log` table (append-only, written by triggers)
- Row-Level Security policies (authenticated users only)
- `updated_at` and audit triggers

### 3. Create user accounts

Supabase dashboard → **Authentication → Users → Add user** — add an email + password for each manager who needs access.

### 4. Open the app

Open `ResourceManager.html` in any browser. On first open you will see a one-time setup screen:

- **Project URL** — found in Supabase → Project Settings → API (e.g. `https://xxxx.supabase.co`)
- **Anon / public key** — the `eyJ...` string under "Project API keys"

These are saved in your browser's localStorage. Sign in with the credentials from step 3.

---

## Data model

Two linked entities — the central design decision.

### Person

| Field | Type | Notes |
|-------|------|-------|
| id | bigint | Database-assigned |
| name | text | Required |
| email | citext | Unique (case-insensitive) |
| role | text | Designation |
| team | enum | AI, ML, DE |
| manager | text | Reporting manager |
| status | enum | Allocated, Free |

### Assignment

| Field | Type | Notes |
|-------|------|-------|
| id | bigint | Database-assigned |
| person\_id | bigint | FK → people.id (cascade delete) |
| client | text | Client name |
| project | text | Required |
| project\_status | enum | Active, On Hold, Completed |
| allocation | smallint | Optional, 0–100 |
| start\_date / end\_date | date | Assignment window; null = open/ongoing |

**Status** is a manual label on the person record — not derived from assignments — so its meaning stays under the manager's control.

---

## Repository structure

```
ResourceManager.html      ← The complete app (open in browser)
supabase_setup.sql        ← Run once in Supabase SQL Editor
README.md                 ← This file
files/
  README.md                         ← Project overview and document index
  Resource_Manager_PRD.md           ← Product Requirements Document
  Resource_Manager_App_Flow.md      ← Data & state flow specification
  Resource_Manager_Tech_Stack.md    ← Technology stack recommendation
  Resource_Manager_Backend_Schema.md← Supabase/Postgres schema reference
  Resource_Manager_Content_Guidelines.md ← Documentation style guide
  Resource_Manager_Implementation_Plan.md← Phased build plan
```

---

## Security note

`ResourceManager.html` contains **no secrets**. Your Supabase URL and anon key are entered at runtime and stored only in your browser's localStorage — they are never written to any file. The repository is safe to make public.

The anon key is a public key by design (it is the key Supabase expects clients to use). Row-Level Security on all tables ensures only authenticated users can read or write data.

---

## Features not in v1

- Role-based permissions (admin vs viewer)
- Per-user edit attribution beyond the audit log
- Notifications when capacity frees up
- Bulk edit / multi-assign
- Utilization-over-time report
