-- Tables, row-level security and privileges.
-- The agent never touches tables: it can only call public.ingest().

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

-- Functions are executable by everyone by default. Turn that off for anything
-- created from here on, then grant explicitly.
alter default privileges revoke execute on functions from public;
alter default privileges in schema public revoke execute on functions from anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;

create table public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.employees (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 100),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.devices (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.employees (id),
  name text not null check (length(trim(name)) between 1 and 100),
  token_hash bytea not null unique,
  agent_version text,
  last_seen_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);
create index devices_employee_idx on public.devices (employee_id);

create table public.segments (
  id uuid primary key, -- created by the agent, so a retry can never count twice
  device_id uuid not null references public.devices (id),
  -- Stamped on arrival: reassigning a Mac must not rewrite history.
  employee_id uuid not null references public.employees (id),
  app_id text not null check (length(app_id) between 1 and 200),
  app_name text not null check (length(app_name) between 1 and 200),
  state text not null check (state in ('active', 'idle', 'processing')),
  started_at timestamptz not null,
  ended_at timestamptz not null,
  received_at timestamptz not null default now(),
  -- The agent closes segments at least every 5 minutes.
  check (ended_at > started_at and ended_at <= started_at + interval '15 minutes')
);
create index segments_employee_time_idx on public.segments (employee_id, started_at);
create index segments_time_idx on public.segments (started_at);
create index segments_device_idx on public.segments (device_id);

-- Only holds the admin's overrides; private.app_category() has the defaults.
create table public.app_categories (
  app_id text primary key check (length(app_id) between 1 and 200),
  category text not null check (category in ('lightroom', 'photoshop', 'other'))
);

create table public.settings (
  id boolean primary key default true check (id), -- exactly one row
  time_zone text not null default 'UTC',
  upload_interval_minutes integer not null default 10
    check (upload_interval_minutes between 5 and 60)
);
insert into public.settings default values;

create function private.check_time_zone() returns trigger
language plpgsql set search_path = '' as $$
begin
  if not exists (select 1 from pg_catalog.pg_timezone_names where name = new.time_zone) then
    raise exception 'Unknown time zone: %', new.time_zone using errcode = '22023';
  end if;
  return new;
end $$;
create trigger settings_time_zone before insert or update of time_zone on public.settings
  for each row execute function private.check_time_zone();

create function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;
revoke all on function private.is_admin() from public;
grant execute on function private.is_admin() to authenticated;

alter table public.admins enable row level security;
alter table public.employees enable row level security;
alter table public.devices enable row level security;
alter table public.segments enable row level security;
alter table public.app_categories enable row level security;
alter table public.settings enable row level security;

create policy admin_read on public.admins for select to authenticated using ((select private.is_admin()));
create policy admin_read on public.devices for select to authenticated using ((select private.is_admin()));
create policy admin_update on public.devices for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy admin_read on public.segments for select to authenticated using ((select private.is_admin()));
create policy admin_all on public.employees for all to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy admin_all on public.app_categories for all to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy admin_read on public.settings for select to authenticated using ((select private.is_admin()));
create policy admin_update on public.settings for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));

revoke all on all tables in schema public from public, anon, authenticated;
grant select on public.admins, public.segments, public.settings to authenticated;
grant select (id, employee_id, name, agent_version, last_seen_at, revoked_at, created_at)
  on public.devices to authenticated; -- everything except token_hash
grant update (name, employee_id, revoked_at) on public.devices to authenticated;
grant select, insert on public.employees to authenticated;
grant update (name, active) on public.employees to authenticated;
grant select, insert, update, delete on public.app_categories to authenticated;
grant update (time_zone, upload_interval_minutes) on public.settings to authenticated;
