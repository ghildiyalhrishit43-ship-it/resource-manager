-- ============================================================
-- Resource Manager — Supabase / PostgreSQL Setup
-- Organisation: ThoughtSol
-- Safe to run multiple times (fully idempotent).
-- ============================================================

-- ------------------------------------------------------------
-- Extensions
-- ------------------------------------------------------------
create extension if not exists citext;

-- ------------------------------------------------------------
-- Enumerated types
-- Uses DO blocks so re-running does not fail if types exist.
-- ------------------------------------------------------------
do $$ begin
  create type team as enum ('AI', 'ML', 'DE');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type person_status as enum ('Allocated', 'Free');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type project_status as enum ('Active', 'On Hold', 'Completed');
exception when duplicate_object then null;
end $$;

-- ------------------------------------------------------------
-- Table: people
-- ------------------------------------------------------------
create table if not exists public.people (
  id         bigint generated always as identity primary key,
  name       text          not null check (length(btrim(name)) > 0),
  email      citext        not null default '',
  role       text          not null default '',
  team       team          not null,
  manager    text          not null default '',
  status     person_status not null,
  created_at timestamptz   not null default now(),
  updated_at timestamptz   not null default now()
);

-- Case-insensitive unique email; allow multiple blank emails
create unique index if not exists people_email_unique
  on public.people (lower(email))
  where email <> '';

-- Email format check (add only if constraint does not already exist)
do $$ begin
  alter table public.people
    add constraint people_email_format
    check (email = '' or email ~* '^[^\s@]+@[^\s@]+\.[^\s@]+$');
exception when duplicate_object then null;
end $$;

-- ------------------------------------------------------------
-- Table: assignments
-- ------------------------------------------------------------
create table if not exists public.assignments (
  id             bigint generated always as identity primary key,
  person_id      bigint         not null references public.people(id) on delete cascade,
  client         text           not null default '',
  project        text           not null check (length(btrim(project)) > 0),
  project_status project_status not null default 'Active',
  allocation     smallint       check (allocation between 0 and 100),
  start_date     date,
  end_date       date,
  created_at     timestamptz    not null default now(),
  updated_at     timestamptz    not null default now(),
  constraint assignments_date_order
    check (end_date is null or start_date is null or end_date >= start_date)
);

-- Prevent duplicate person + client + project (case-insensitive, trimmed)
create unique index if not exists assignments_unique_link
  on public.assignments (person_id, lower(btrim(client)), lower(btrim(project)));

create index if not exists assignments_person_id_idx
  on public.assignments (person_id);

-- ------------------------------------------------------------
-- Table: audit_log
-- ------------------------------------------------------------
create table if not exists public.audit_log (
  id         bigint      generated always as identity primary key,
  table_name text        not null,
  row_id     bigint      not null,
  action     text        not null check (action in ('INSERT', 'UPDATE', 'DELETE')),
  actor      uuid        references auth.users(id),
  changed_at timestamptz not null default now(),
  old_data   jsonb,
  new_data   jsonb
);

create index if not exists audit_log_table_row_idx
  on public.audit_log (table_name, row_id);

create index if not exists audit_log_actor_idx
  on public.audit_log (actor);

-- ------------------------------------------------------------
-- Function + triggers: maintain updated_at
-- ------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists people_set_updated_at on public.people;
create trigger people_set_updated_at
  before update on public.people
  for each row execute function public.set_updated_at();

drop trigger if exists assignments_set_updated_at on public.assignments;
create trigger assignments_set_updated_at
  before update on public.assignments
  for each row execute function public.set_updated_at();

-- ------------------------------------------------------------
-- Function + triggers: audit log
-- ------------------------------------------------------------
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

drop trigger if exists people_audit on public.people;
create trigger people_audit
  after insert or update or delete on public.people
  for each row execute function public.write_audit();

drop trigger if exists assignments_audit on public.assignments;
create trigger assignments_audit
  after insert or update or delete on public.assignments
  for each row execute function public.write_audit();

-- ------------------------------------------------------------
-- Row-Level Security
-- ------------------------------------------------------------
alter table public.people      enable row level security;
alter table public.assignments enable row level security;
alter table public.audit_log   enable row level security;

drop policy if exists people_all      on public.people;
drop policy if exists assignments_all on public.assignments;
drop policy if exists audit_read      on public.audit_log;

create policy people_all on public.people
  for all to authenticated using (true) with check (true);

create policy assignments_all on public.assignments
  for all to authenticated using (true) with check (true);

create policy audit_read on public.audit_log
  for select to authenticated using (true);

-- ------------------------------------------------------------
-- Done.
-- Next: Supabase → Authentication → Users → invite managers.
-- Then open ResourceManager.html and enter your project URL
-- and anon key when prompted.
-- ------------------------------------------------------------
