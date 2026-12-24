-- The website in front in Chrome and Safari, and friendly names for websites.
-- Only the site name, such as web.whatsapp.com: never a full address, title or search.

create function private.is_site(p_site text) returns boolean
language sql immutable set search_path = '' as $$
  select p_site ~ '^[a-z0-9_]([a-z0-9._-]{0,251}[a-z0-9_])?$';
$$;

alter table public.segments add column site text check (private.is_site(site));

-- A name also covers subdomains: whatsapp.com names web.whatsapp.com.
create table public.site_names (
  site text primary key check (private.is_site(site)),
  name text not null check (length(trim(name)) between 1 and 100)
);
insert into public.site_names values ('whatsapp.com', 'WhatsApp');

alter table public.site_names enable row level security;
create policy admin_all on public.site_names for all to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
revoke all on public.site_names from public, anon, authenticated;
grant select, insert, update, delete on public.site_names to authenticated;

-- The most specific name wins; a site without one shows its address.
create function private.site_name(p_site text) returns text
language sql stable set search_path = '' as $$
  select coalesce(
    (select n.name from public.site_names n
      where p_site = n.site or right(p_site, length(n.site) + 1) = '.' || n.site
      order by length(n.site) desc limit 1),
    p_site);
$$;

create or replace function public.ingest(p_token text, p_segments jsonb, p_agent_version text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_device public.devices;
  v_row jsonb;
  v_start timestamptz;
  v_end timestamptz;
  v_accepted integer := 0;
  v_duplicates integer := 0;
  v_rejected integer := 0;
  v_count integer;
begin
  select * into v_device from public.devices
    where token_hash = private.hash_token(p_token) and revoked_at is null;
  if not found then
    raise sqlstate 'PT403' using message = 'Unknown or revoked device';
  end if;
  if p_segments is null or jsonb_typeof(p_segments) <> 'array' or jsonb_array_length(p_segments) > 500 then
    raise sqlstate 'PT400' using message = 'Expected an array of at most 500 segments';
  end if;

  for v_row in select value from jsonb_array_elements(p_segments) loop
    -- One bad row is counted and skipped, so it can never block a Mac's queue.
    begin
      v_start := (v_row ->> 'started_at')::timestamptz;
      v_end := (v_row ->> 'ended_at')::timestamptz;
      if v_start is null or v_end is null
         or v_end > now() + interval '1 day' or v_start < now() - interval '60 days' then
        raise exception 'Time out of range' using errcode = '22008';
      end if;
      insert into public.segments (id, device_id, employee_id, app_id, app_name, state, started_at, ended_at,
                                   screen_on, mouse_seconds, site)
      values ((v_row ->> 'id')::uuid, v_device.id, v_device.employee_id, v_row ->> 'app_id',
              v_row ->> 'app_name', v_row ->> 'state', v_start, v_end,
              coalesce((v_row ->> 'screen_on')::boolean, true),
              -- Rounding in transit must not make movement longer than the segment.
              least(coalesce((v_row ->> 'mouse_seconds')::double precision, 0),
                    extract(epoch from v_end - v_start)),
              -- Anything but a plain site name is dropped, never stored; the segment is kept.
              case when private.is_site(v_row ->> 'site') then v_row ->> 'site' end)
      on conflict (id) do nothing;
      get diagnostics v_count = row_count;
      v_accepted := v_accepted + v_count;
      v_duplicates := v_duplicates + 1 - v_count;
    exception when data_exception or integrity_constraint_violation then
      v_rejected := v_rejected + 1;
    end;
  end loop;

  update public.devices
    set last_seen_at = now(), agent_version = coalesce(left(p_agent_version, 50), agent_version)
    where id = v_device.id;

  return jsonb_build_object(
    'accepted', v_accepted, 'duplicates', v_duplicates, 'rejected', v_rejected,
    'upload_interval_minutes', (select upload_interval_minutes from public.settings));
end $$;

-- Active browser time per website. A null site is browser time without a known website.
create function public.top_sites(p_employee_id uuid, p_from date, p_to date)
returns table (site text, seconds bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  perform private.require_admin();
  select s.time_zone into v_tz from public.settings s;
  return query
    with sites as (
      select g.site as address, sum(extract(epoch from g.ended_at - g.started_at)) as secs
      from public.segments g
      where g.employee_id = p_employee_id and g.state = 'active'
        and (g.site is not null or g.app_id in ('com.google.Chrome', 'com.apple.Safari'))
        and g.started_at >= p_from::timestamp at time zone v_tz
        and g.started_at < (p_to + 1)::timestamp at time zone v_tz
      group by g.site
    )
    select private.site_name(s.address), round(sum(s.secs))::bigint
    from sites s group by 1 order by 2 desc limit 20;
end $$;

-- Websites seen in the last 90 days, for the naming screen.
create function public.known_sites()
returns table (site text, name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return query
    select s.address, private.site_name(s.address)
    from (select distinct g.site as address from public.segments g
          where g.site is not null and g.started_at > now() - interval '90 days') s
    order by 1;
end $$;

-- The result gains a column, so it has to be replaced rather than updated.
drop function public.day_timeline(uuid, date);
create function public.day_timeline(p_employee_id uuid, p_day date)
returns table (app_name text, site text, category text, state text, started_at timestamptz, ended_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  perform private.require_admin();
  select s.time_zone into v_tz from public.settings s;
  return query
    select g.app_name, private.site_name(g.site), private.app_category(g.app_id), g.state, g.started_at, g.ended_at
    from public.segments g
    where g.employee_id = p_employee_id
      and g.started_at >= p_day::timestamp at time zone v_tz
      and g.started_at < (p_day + 1)::timestamp at time zone v_tz
    order by g.started_at, g.id;
end $$;

revoke all on function private.is_site(text), private.site_name(text) from public, anon, authenticated;
grant execute on function private.is_site(text) to authenticated; -- checked when the admin saves a name
revoke all on function public.top_sites(uuid, date, date), public.known_sites(), public.day_timeline(uuid, date)
  from public, anon, authenticated;
grant execute on function public.top_sites(uuid, date, date), public.known_sites(), public.day_timeline(uuid, date)
  to authenticated;
