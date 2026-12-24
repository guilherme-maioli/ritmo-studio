-- The agent's only entry point, plus admin-only device and reporting functions.

create function private.hash_token(p_token text) returns bytea
language sql immutable set search_path = '' as $$
  select pg_catalog.sha256(pg_catalog.convert_to(p_token, 'UTF8'));
$$;

create function private.require_admin() returns void
language plpgsql stable set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'Admins only' using errcode = '42501';
  end if;
end $$;

create function private.app_category(p_app_id text) returns text
language sql stable set search_path = '' as $$
  select coalesce(
    (select c.category from public.app_categories c where c.app_id = p_app_id),
    case
      when p_app_id ilike 'com.adobe.%lightroom%' then 'lightroom'
      when p_app_id ilike 'com.adobe.photoshop%' then 'photoshop'
      else 'other'
    end);
$$;

create function public.ingest(p_token text, p_segments jsonb, p_agent_version text default null)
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
      insert into public.segments (id, device_id, employee_id, app_id, app_name, state, started_at, ended_at)
      values ((v_row ->> 'id')::uuid, v_device.id, v_device.employee_id, v_row ->> 'app_id',
              v_row ->> 'app_name', v_row ->> 'state', v_start, v_end)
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

-- Both return the token in clear text once; only its hash is stored.
create function public.create_device(p_employee_id uuid, p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_token text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  perform private.require_admin();
  insert into public.devices (employee_id, name, token_hash)
    values (p_employee_id, p_name, private.hash_token(v_token));
  return v_token;
end $$;

create function public.reissue_device_token(p_device_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v_token text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  perform private.require_admin();
  update public.devices set token_hash = private.hash_token(v_token), revoked_at = null
    where id = p_device_id;
  if not found then
    raise exception 'No such device' using errcode = 'P0002';
  end if;
  return v_token;
end $$;

-- One row per employee and day (studio time zone), in seconds.
-- A segment belongs to the day it started; segments last at most minutes.
create function public.daily_summary(p_from date, p_to date)
returns table (employee_id uuid, day date, lightroom bigint, photoshop bigint, other bigint,
               processing bigint, idle bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  perform private.require_admin();
  select s.time_zone into v_tz from public.settings s;
  return query
    with rows as (
      select g.employee_id, (g.started_at at time zone v_tz)::date as d, g.app_id, g.state,
             sum(extract(epoch from g.ended_at - g.started_at)) as secs
      from public.segments g
      where g.started_at >= p_from::timestamp at time zone v_tz
        and g.started_at < (p_to + 1)::timestamp at time zone v_tz
      group by 1, 2, 3, 4
    ), categorised as (
      select r.*, private.app_category(r.app_id) as cat from rows r
    )
    select c.employee_id, c.d,
      coalesce(round(sum(c.secs) filter (where c.state = 'active' and c.cat = 'lightroom')), 0)::bigint,
      coalesce(round(sum(c.secs) filter (where c.state = 'active' and c.cat = 'photoshop')), 0)::bigint,
      coalesce(round(sum(c.secs) filter (where c.state = 'active' and c.cat = 'other')), 0)::bigint,
      coalesce(round(sum(c.secs) filter (where c.state = 'processing')), 0)::bigint,
      coalesce(round(sum(c.secs) filter (where c.state = 'idle')), 0)::bigint
    from categorised c group by 1, 2 order by 2, 1;
end $$;

create function public.top_apps(p_employee_id uuid, p_from date, p_to date)
returns table (app_id text, app_name text, category text, seconds bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  perform private.require_admin();
  select s.time_zone into v_tz from public.settings s;
  return query
    select g.app_id, max(g.app_name), private.app_category(g.app_id),
           round(sum(extract(epoch from g.ended_at - g.started_at)))::bigint
    from public.segments g
    where g.employee_id = p_employee_id and g.state = 'active'
      and g.started_at >= p_from::timestamp at time zone v_tz
      and g.started_at < (p_to + 1)::timestamp at time zone v_tz
    group by g.app_id order by 4 desc limit 10;
end $$;

create function public.day_timeline(p_employee_id uuid, p_day date)
returns table (app_name text, category text, state text, started_at timestamptz, ended_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  perform private.require_admin();
  select s.time_zone into v_tz from public.settings s;
  return query
    select g.app_name, private.app_category(g.app_id), g.state, g.started_at, g.ended_at
    from public.segments g
    where g.employee_id = p_employee_id
      and g.started_at >= p_day::timestamp at time zone v_tz
      and g.started_at < (p_day + 1)::timestamp at time zone v_tz
    order by g.started_at, g.id;
end $$;

-- Apps seen in the last 90 days, for the category screen.
create function public.known_apps()
returns table (app_id text, app_name text, category text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return query
    select g.app_id, max(g.app_name), private.app_category(g.app_id)
    from public.segments g where g.started_at > now() - interval '90 days'
    group by g.app_id order by 2;
end $$;

create function private.purge_old_segments() returns void
language sql security definer set search_path = '' as $$
  delete from public.segments where started_at < now() - interval '12 months';
$$;

revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.is_admin() to authenticated;
revoke all on all functions in schema public from public, anon, authenticated;
grant execute on function public.ingest(text, jsonb, text) to anon;
grant execute on function public.create_device(uuid, text), public.reissue_device_token(uuid),
  public.daily_summary(date, date), public.top_apps(uuid, date, date),
  public.day_timeline(uuid, date), public.known_apps() to authenticated;

create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('purge-old-segments', '0 3 * * *', 'select private.purge_old_segments()');
