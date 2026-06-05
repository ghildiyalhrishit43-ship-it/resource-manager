# Resource Manager — Product Requirements Document

**Organization:** ThoughtSol
**Version:** 1.0 (Draft)
**Status:** For Review
**Document owner:** Resource / Delivery Management
**Date:** June 2026

---

## Contents

1. [Overview](#1-overview)
2. [Problem Statement & Goals](#2-problem-statement--goals)
3. [Target Users](#3-target-users)
4. [Scope](#4-scope)
5. [Functional Requirements](#5-functional-requirements)
6. [Data Model](#6-data-model)
7. [Non-Functional Requirements](#7-non-functional-requirements)
8. [Assumptions & Constraints](#8-assumptions--constraints)
9. [Success Metrics](#9-success-metrics)
10. [Phasing & Future Considerations](#10-phasing--future-considerations)

---

## 1. Overview

Resource Manager is an internal web tool that gives resource and delivery managers a single, reliable view of who is working on which client and project. It replaces a manually maintained Excel workbook in which the same person was repeated across many rows, person details drifted out of sync, and answering a simple question — "who is staffed on this client right now?" — required scanning and filtering by hand.

The tool is built around a clean, normalized data model: each person exists once, and assignments link people to client projects. This removes the duplication and counting errors inherent in the spreadsheet and makes the staffing picture trustworthy at a glance.

---

## 2. Problem Statement & Goals

### 2.1 Problem

Resource managers lack a fast, accurate way to see how people are deployed across clients and projects. The existing Excel workbook conflates a person with each of their project assignments, so headcount is ambiguous, edits are error-prone, and staffing questions take manual effort to answer.

### 2.2 Primary goal

Enable a resource manager to answer "who is on client X?" (and the inverse, "what is person Y on?") instantly and correctly, from a live and consistent dataset.

### 2.3 Secondary goals

- Maintain a single source of truth for each person, edited in one place.
- Surface free / available capacity so it can be deployed.
- Show how utilization is distributed across teams and over time.
- Support staffing a project by viewing it from the project's perspective.

---

## 3. Target Users

The product is scoped for a single, trusted internal audience rather than a broad multi-tenant user base.

| User | Needs | Usage |
|------|-------|-------|
| **Resource / Delivery Manager** (primary) | See staffing across clients/projects; identify free people; keep allocation data current | Daily / weekly; the main editor and viewer |
| Team leads (secondary, future) | Visibility into their team's allocation | Occasional; read-oriented |
| Leadership (secondary, future) | High-level utilization trends | Periodic; reporting only |

**Scale:** The tool is designed for **under 50 people** under management. This keeps the architecture simple and informs the decision to defer authentication.

---

## 4. Scope

### 4.1 In scope for v1

- **People management:** one record per person with role, team, reporting manager, and a manual status label (Allocated, Free).
- **Assignment management:** link a person to a client + project, with project status and optional allocation percentage.
- **Assignment date ranges** (start / end) to capture history — who was on what, and when.
- **Dashboard:** headline counts, client → project → people mapping, team-wise breakdown, and free-capacity list.
- **Project-centric view:** see a project and the people staffed on it, to support staffing decisions.
- **Reports / charts:** utilization over time.
- **Search and filtering** across people, clients, and projects.
- **CSV import and export** for interoperability with the existing spreadsheet workflow.
- **Supabase backend** — data lives in a shared Postgres database; every change is recorded in an audit log attributed to the logged-in user.
- **Email / password login** via Supabase Auth.

### 4.2 Out of scope for v1

- Role-based permissions (admin vs viewer) — all authenticated users can read and write.
- Per-user attribution beyond the audit log.
- Notifications or alerts (e.g. when someone frees up).
- Bulk edit / multi-assign in a single action.
- Granular allocation modelling beyond the status label and optional percentage.
- Integration with HR, finance, or external project-management systems.

---

## 5. Functional Requirements

Requirements are grouped by area. Priority uses MoSCoW: Must, Should, Could.

### 5.1 People

| ID | Requirement | Priority |
|----|-------------|----------|
| P-1 | Create, edit, and delete a person with name, email, role, team, manager, and status. | Must |
| P-2 | Enforce a single record per person; prevent duplicate emails. | Must |
| P-3 | Validate input: required name, valid email format, status and team from a fixed list. | Must |
| P-4 | Deleting a person removes their assignments (cascade), with confirmation. | Must |
| P-5 | Show each person's current assignment count. | Should |

### 5.2 Assignments

| ID | Requirement | Priority |
|----|-------------|----------|
| A-1 | Create, edit, and delete an assignment linking a person to a client + project. | Must |
| A-2 | Capture project status (Active, On Hold, Completed) and optional allocation %. | Must |
| A-3 | Capture assignment start and end dates to preserve history. | Must |
| A-4 | Prevent the exact same person + client + project being added twice. | Must |
| A-5 | Constrain allocation percentage to 0–100. | Must |

### 5.3 Dashboard & views

| ID | Requirement | Priority |
|----|-------------|----------|
| D-1 | Headline counts: total people and counts by status. | Must |
| D-2 | Client → project → people mapping answering "who is on client X?" | Must |
| D-3 | Team-wise breakdown by status with totals. | Must |
| D-4 | Free / available capacity list. | Must |
| D-5 | Project-centric view to support staffing a project. | Must |
| D-6 | Flag over-allocation when a person's allocation %s exceed 100. | Should |

### 5.4 Reporting

| ID | Requirement | Priority |
|----|-------------|----------|
| R-1 | Utilization-over-time chart using assignment date ranges. | Must |
| R-2 | Filter reports by team and date range. | Should |
| R-3 | Export the current view / report data. | Should |

### 5.5 Data management

| ID | Requirement | Priority |
|----|-------------|----------|
| M-1 | Search across people, clients, and projects. | Must |
| M-2 | Filter people by team and status. | Must |
| M-3 | Import data from CSV, with a confirmation step before replacing data. | Must |
| M-4 | Export all data to CSV. | Must |
| M-5 | Persist data locally between sessions, with a visible error if a save fails. | Must |
| M-6 | Reset to the original imported dataset. | Could |

---

## 6. Data Model

The model is normalized into two linked entities. This is the central design decision that distinguishes the tool from the spreadsheet it replaces.

### 6.1 Person

| Field | Type | Notes |
|-------|------|-------|
| id | number | Unique identifier |
| name | text | Required |
| email | text | Unique; used to identify a person |
| role | text | Designation |
| team | enum | AI, ML, DE |
| manager | text | Reporting manager |
| status | enum | Allocated, Free (manual) |

### 6.2 Assignment

| Field | Type | Notes |
|-------|------|-------|
| id | number | Unique identifier |
| personId | number | Links to `Person.id` |
| client | text | Client name |
| project | text | Project name; required |
| projectStatus | enum | Active, On Hold, Completed |
| allocation | number | Optional, 0–100 |
| startDate / endDate | date | Defines the assignment's active window (history) |

**Status logic:** A person's overall status is a manual label set on the person record, *not* inferred from assignments. Dashboard counts read this label directly, by explicit decision, to keep the meaning under the manager's control.

---

## 7. Non-Functional Requirements

- **Usability:** A resource manager should answer a staffing question within a few seconds of opening the tool, with no training.
- **Data integrity:** Validation prevents duplicate people, duplicate assignments, and out-of-range values; deletes cascade cleanly so no orphaned records remain.
- **Reliability:** Saves are persisted automatically; a save or import failure is surfaced visibly rather than failing silently.
- **Performance:** Designed for under 50 people and their assignments; all views are computed instantly client-side.
- **Portability:** CSV import/export keeps the tool interoperable with the existing spreadsheet during transition.
- **Maintainability:** The normalized model ports directly to a database if the tool later needs a backend, with no redesign.

---

## 8. Assumptions & Constraints

1. The user group is trusted and internal; all authenticated users share the same read/write access in v1.
2. Every change is attributed to the logged-in user via the audit log.
3. A person's status is maintained manually and is authoritative for reporting.
4. Scale stays small (under 50 people).
5. Existing data will be migrated in via CSV from the current workbook.

---

## 9. Success Metrics

| Metric | Target |
|--------|--------|
| **Primary:** time to answer "who is on client X?" | Under ~5 seconds, every time |
| Accuracy of staffing data vs reality | No duplicate or orphaned records |
| Migration off the spreadsheet | Excel workbook retired for day-to-day use |
| Free-capacity visibility | Available people identifiable at a glance |

**Definition of done for v1:** A resource manager can open the tool and immediately, correctly answer who is staffed on any given client or project, from data they trust.

---

## 10. Phasing & Future Considerations

### 10.1 v1 (this document)

Normalized people + assignments, dashboard, project-centric view, date-range history, search/filter, CSV import/export, Supabase backend, email/password login, audit log.

### 10.2 Later

- Authentication and role-based view/edit permissions.
- Per-user edit attribution and a full change log.
- Notifications when capacity frees up.
- Bulk edit and multi-assign.
- Backend + shared database for true multi-user concurrency.
- Integrations with HR / PM / finance systems.
