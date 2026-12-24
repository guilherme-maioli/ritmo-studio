-- Screen time (display on and unlocked) and how long the pointer was moving.
-- Durations only: no positions and no clicks.

alter table public.segments
  add column screen_on boolean not null default true,
  add column mouse_seconds double precision not null default 0
    check (mouse_seconds >= 0 and mouse_seconds <= 900);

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
                                   screen_on, mouse_seconds)
      values ((v_row ->> 'id')::uuid, v_device.id, v_device.employee_id, v_row ->> 'app_id',
              v_row ->> 'app_name', v_row ->> 'state', v_start, v_end,
              coalesce((v_row ->> 'screen_on')::boolean, true),
              -- Rounding in transit must not make movement longer than the segment.
              least(coalesce((v_row ->> 'mouse_seconds')::double precision, 0),
                    extract(epoch from v_end - v_start)))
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

-- The result gains two columns, so it has to be replaced rather than updated.
drop function public.daily_summary(date, date);

-- One row per employee and day (studio time zone), in seconds.
-- A segment belongs to the day it started; segments last at most minutes.
create function public.daily_summary(p_from date, p_to date)
returns table (employee_id uuid, day date, lightroom bigint, photoshop bigint, other bigint,
               processing bigint, idle bigint, screen bigint, mouse bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  perform private.require_admin();
  select s.time_zone into v_tz from public.settings s;
  return query
    with rows as (
      select g.employee_id, (g.started_at at time zone v_tz)::date as d, g.app_id, g.state,
             sum(extract(epoch from g.ended_at - g.started_at)) as secs,
             sum(extract(epoch from g.ended_at - g.started_at)) filter (where g.screen_on) as screen_secs,
             sum(g.mouse_seconds) as mouse_secs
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
      coalesce(round(sum(c.secs) filter (where c.state = 'idle')), 0)::bigint,
      coalesce(round(sum(c.screen_secs)), 0)::bigint,
      coalesce(round(sum(c.mouse_secs)), 0)::bigint
    from categorised c group by 1, 2 order by 2, 1;
end $$;

revoke all on function public.daily_summary(date, date) from public, anon, authenticated;
grant execute on function public.daily_summary(date, date) to authenticated;
