-- What each Mac last reported, and activity kept for 15 days instead of 12 months.

-- Serves "the latest segment of this Mac" and still covers the foreign key.
create index segments_device_time_idx on public.segments (device_id, started_at desc);
drop index public.segments_device_idx;

-- One row per Mac in use. Both times come from the same moment, so they can be compared.
create function public.latest_activity()
returns table (device_id uuid, employee_id uuid, last_seen_at timestamptz,
               app_name text, state text, ended_at timestamptz, last_active_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return query
    select d.id, d.employee_id, d.last_seen_at, l.app_name, l.state, l.ended_at, a.ended_at
    from public.devices d
    -- A reassigned Mac must not show the previous person's activity.
    left join lateral (
      select g.app_name, g.state, g.ended_at from public.segments g
      where g.device_id = d.id and g.employee_id = d.employee_id
      order by g.started_at desc limit 1) l on true
    left join lateral (
      select g.ended_at from public.segments g
      where g.device_id = d.id and g.employee_id = d.employee_id and g.state = 'active'
      order by g.started_at desc limit 1) a on true
    where d.revoked_at is null;
end $$;

revoke all on function public.latest_activity() from public, anon, authenticated;
grant execute on function public.latest_activity() to authenticated;

-- Keeps today and the 14 days before it. Whole studio days, so the oldest day is never half deleted.
-- The nightly job from the second migration already calls this. RETENTION_DAYS in dates.ts must match.
create or replace function private.purge_old_segments() returns void
language sql security definer set search_path = '' as $$
  delete from public.segments g using public.settings s
  where g.started_at < ((now() at time zone s.time_zone)::date - 14)::timestamp at time zone s.time_zone;
$$;
