# Resource Manager — Documentation Style Guide

**Audience:** Claude Code (and any agent or person generating documentation for this project)
**Purpose:** Define how to write all documentation and help content for Resource Manager, so every document reads as if one careful author wrote it.
**Voice reference:** the existing `Resource_Manager_PRD.md`, `Resource_Manager_App_Flow.md`, `README.md`, and `Resource_Manager_Tech_Stack.md`. When this guide and those documents disagree, those documents win and this guide should be corrected.

This is a prescriptive guide. Rules use **must** (required), **should** (default unless there's a reason not to), and **avoid** (do not do unless explicitly asked).

---

## Contents

1. [Voice & Tone](#1-voice--tone)
2. [Document Structure](#2-document-structure)
3. [Headings](#3-headings)
4. [Sentences & Paragraphs](#4-sentences--paragraphs)
5. [Lists vs Tables vs Prose](#5-lists-vs-tables-vs-prose)
6. [Tables](#6-tables)
7. [Code & Technical Notation](#7-code--technical-notation)
8. [Terminology & Naming](#8-terminology--naming)
9. [Formatting Mechanics](#9-formatting-mechanics)
10. [Document-Type Templates](#10-document-type-templates)
11. [Quality Checklist](#11-quality-checklist)
12. [Worked Examples](#12-worked-examples)

---

## 1. Voice & Tone

The established voice is **clean, professional, and plain**. Concretely:

- **Direct and declarative.** State what is true. "The model is normalized into two linked entities." Not "It could be said that the model has been designed in a way that is normalized."
- **Plain over clever.** Prefer the ordinary word. "Use" not "utilize". "Build" not "leverage". "About" not "approximately" unless precision matters.
- **Honest about trade-offs.** The existing docs name limitations openly (e.g. "browser-local means data lives on one machine"). Documentation must do the same: state the constraint, then the mitigation. Never oversell.
- **Confident, not hedged.** Avoid "might possibly", "in some sense", "arguably". If something is a recommendation, say so once and own it.
- **Reasoned, not asserted.** Where a choice is non-obvious, give the one-line reason. The existing tables routinely carry a "why" column. Follow that habit.

Rules:
- Write in **third person** about the system ("the tool", "the app", "a person record"). Avoid "we" except in clearly editorial framing sections, and avoid "you" except in end-user help (§10.4).
- Use **present tense** for how the system behaves ("Deleting a person removes their assignments"). Use future tense only for genuinely planned work.
- **Avoid marketing language.** No "powerful", "seamless", "cutting-edge", "robust" as filler. If a thing is robust, show why; don't label it.
- **Avoid filler intensifiers:** "very", "really", "extremely", "simply", "just", "of course", "obviously".

---

## 2. Document Structure

Every document **must** open with a metadata block, then (for anything longer than ~2 screens) a Contents list, then the body.

**Metadata block** (bold labels, one per line) — include the subset that applies:

```
**Audience:** ...
**Purpose:** ...
**Inputs / Source of truth:** ...
**Version:** ...
**Status:** ...
```

Rules:
- The first body section orients the reader: what this is and what it covers. Do not start with deep detail.
- Sections **should** be numbered (`## 1.`, `## 2.`) in specification and reference documents. End-user help (§10.4) may use unnumbered headings.
- A horizontal rule (`---`) **should** separate the metadata/contents from the body and may separate major sections in long documents (the PRD uses them between sections; the app-flow doc uses them sparingly). Be consistent within a single document.
- End a document on substance — a checklist, a build order, a bottom-line summary. Avoid trailing filler or a generic "Conclusion" that repeats the intro.

---

## 3. Headings

- Use sentence-style capitalization for prose headings is **not** the house style; the existing docs use **Title Case for top-level numbered sections** ("Functional Requirements", "Data Persistence") and Title Case or short phrases for subsections. Match that.
- `#` (H1) is the document title only — one per document.
- `##` (H2) for numbered top-level sections.
- `###` (H3) for subsections, numbered as `3.1`, `3.2`.
- Avoid going deeper than H3. If you need H4, the section probably wants to be a table or a list instead.
- Headings **must** be descriptive nouns or noun phrases, not questions or sentences. "Backend Seam & Migration Path", not "How does the backend work?".

---

## 4. Sentences & Paragraphs

- **One idea per sentence.** Break compound sentences. The existing docs favor short, load-bearing sentences.
- **Paragraphs are short** — typically 2–4 sentences. A paragraph that runs longer should usually become a list or table.
- **Lead with the point.** The first sentence of a paragraph states its conclusion; the rest support it.
- Define a term or acronym on first use, then use it consistently. Do not introduce a synonym later (see §8).
- **Avoid** rhetorical questions, second-person address (outside end-user help), and exclamation marks.

---

## 5. Lists vs Tables vs Prose

Choose the format by the shape of the content. This is a decision rule, not a preference:

- **Prose** — for reasoning, explanation, and anything where the connections between ideas matter. Default for narrative sections (Overview, Principles, reasoning paragraphs).
- **Bulleted list** — for a set of peer items with no strong internal structure (e.g. "secondary goals", "what we are not using"). Each bullet **should** be a full thought; one line where possible, never a single bare word.
- **Numbered list** — for ordered steps, sequences, or items that will be referenced by number (build order, load flow, assumptions).
- **Table** — when every item shares the same 2–4 attributes (requirements with ID/text/priority; fields with name/type/notes; choices with option/reason). If you find yourself repeating the same labels across bullets, convert to a table.

Rule: **do not over-format.** Not every section needs a list. Reasoning belongs in prose; the existing Overview and Principles sections are prose for a reason.

---

## 6. Tables

Tables are heavily used in these docs and **must** follow a consistent pattern:

- A header row with short, Title-Case labels.
- 2–4 columns. More than four columns is hard to read in Markdown; reconsider the structure.
- Keep cells terse — a phrase, not a paragraph. Detail that doesn't fit belongs in prose near the table.
- For requirements tables, **must** use stable IDs in the first column (`P-1`, `A-2`, `D-3`) and a priority column using MoSCoW (`Must` / `Should` / `Could`) where priority applies.
- For field/schema tables, use the columns `Field | Type | Notes`.
- For decision tables, include a reason/why column — never list a choice without its justification.

---

## 7. Code & Technical Notation

- Use **fenced code blocks** with a language tag for code, schemas, and command snippets (```` ```typescript ````, ```` ```bash ````).
- Use **inline code** for: field names (`personId`), types (`Person`), enum values (`"Allocated"`), keys (`rm:v2:state`), commands, file names (`ResourceManagerPro.jsx`), and literal UI strings when referenced as data.
- When describing a data shape, prefer a typed code block over a prose description (the app-flow and tech-stack docs do this).
- Mark implementation status explicitly when relevant, using the established tags **[built]** and **[planned]**. Do not silently mix what exists with what is proposed.
- Refer to requirements by their ID (e.g. "satisfies D-2") to tie documents together.

---

## 8. Terminology & Naming

Consistency of terms is mandatory. Use exactly these, every time:

| Use | Not |
|-----|-----|
| person / people (the records) | employee, resource, user (when meaning a person record) |
| assignment | allocation-row, mapping, posting |
| status (the manual label) | state, availability (when meaning the label) |
| allocation % | utilization (when meaning the field) |
| client | customer, account |
| project | engagement, workstream |
| dashboard | overview screen, home |
| the tool / the app | the system, the platform, the solution |

Notes:
- "Utilization" is reserved for the over-time report concept (R-1), not for a person's status or an assignment's percentage. Keep that distinction.
- The product name is **Resource Manager** (two words, both capitalized). Not "ResourceManager", "RM" (except as the logo mark), or "the Resource Management tool".
- Entity and field names in running text **must** match the code exactly: `personId`, not "person ID" or "PersonID", when referring to the field.

---

## 9. Formatting Mechanics

- **Bold** for the first mention of a key term being defined, for table labels in metadata blocks, and for the lead word of a definitional bullet. Avoid bold as general emphasis sprinkled through prose.
- *Italics* sparingly — for a contrasted word or a document title in running text. Avoid italic paragraphs.
- Use an em dash (—) for parenthetical breaks, set without surrounding spaces only if matching existing style; the existing docs use spaced em dashes (" — "). Match that.
- Use real arrows (`→`) for flows ("client → project → people"), matching existing usage.
- Numbers: spell out zero through nine in prose unless paired with a unit or used as data ("under 50 people", "0–100", "2–4 sentences"). Ranges use an en dash (0–100).
- Avoid trailing whitespace and avoid more than one consecutive blank line.
- File names and the four source documents **should** be referenced by their exact filenames when pointing to them.

---

## 10. Document-Type Templates

Different document types have different shapes. Match the type.

### 10.1 Specification / reference (e.g. app flow, data model)
Precise, exhaustive, prescriptive. Typed code blocks for shapes. Status tags. Invariants stated explicitly. Edge cases enumerated, not implied. Reader is an implementer; leave nothing ambiguous.

### 10.2 Requirements (PRD-style)
Numbered sections, requirements tables with IDs and MoSCoW priorities, explicit in-scope / out-of-scope lists, assumptions and success metrics. State decisions and their consequences (including the uncomfortable ones).

### 10.3 Recommendation (tech-stack style)
Lead with guiding principles, give a stack/decision summary table, then justify each choice against a real constraint. Include a "what we are deliberately not using" section and an honest risks/trade-offs table. End with a bottom-line paragraph.

### 10.4 End-user help / how-to
The only document type that addresses the reader as **"you"** and may use unnumbered, task-oriented headings ("Adding a person", "Finding who's on a client"). Steps as numbered lists. Plain language, no jargon beyond the product's own terms (§8). Short. Still no marketing tone.

### 10.5 README / project overview
Orientation first: what the tool does and why it exists. A before/after or summary table is welcome. Link to the deeper documents rather than duplicating them. Keep it skimmable.

---

## 11. Quality Checklist

Before considering any document done, verify:

- [ ] Opens with a metadata block; long docs have a Contents list.
- [ ] First section orients the reader before any deep detail.
- [ ] Terminology matches §8 exactly, with no synonyms introduced.
- [ ] Entity/field names match the code casing (`personId`, `Person`, `"Allocated"`).
- [ ] Format fits the content: prose for reasoning, tables for repeated attributes, numbered lists for sequences.
- [ ] Tables have ≤4 columns, terse cells, and a reason column where a choice is presented.
- [ ] Requirements (if any) carry stable IDs and MoSCoW priorities.
- [ ] `[built]` vs `[planned]` used wherever existing and proposed behavior coexist.
- [ ] Trade-offs and limitations are stated, not hidden.
- [ ] No marketing language, filler intensifiers, rhetorical questions, or exclamation marks.
- [ ] Present tense for current behavior; future tense only for planned work.
- [ ] Ends on substance (checklist, summary, next steps), not filler.

---

## 12. Worked Examples

Each pair shows the house style versus a violation.

**Stating a decision**
- Write: "Use IndexedDB rather than a single JSON blob. A blob rewrites the whole dataset on every change and offers no structured lookup."
- Avoid: "We've chosen to leverage the powerful IndexedDB technology which provides a really robust and seamless storage solution!"

**Describing behavior**
- Write: "Deleting a person removes their assignments (cascade), with confirmation."
- Avoid: "When you delete a person, the system will then go ahead and also handle the removal of any assignments that might be associated with them."

**A field definition**
- Write: `allocation: string  // "" = unset, else "0".."100"`
- Avoid: "The allocation is basically a value that represents how much someone is allocated, stored as a string for various reasons."

**An honest limitation**
- Write: "Browser-local persistence means data lives on one machine. For a single resource manager this is acceptable; a second concurrent user is the trigger to add a backend."
- Avoid: "Storage is handled locally for maximum performance and convenience." (hides the constraint)

**Terminology**
- Write: "Each person has one record; assignments link a person to a project."
- Avoid: "Each employee has a profile; postings connect a resource to an engagement." (four off-list terms)
