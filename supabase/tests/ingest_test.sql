begin;
create extension if not exists pgtap with schema extensions;
-- Undone by the rollback at the end.
truncate public.segments, public.devices, public.employees, public.admins, public.app_categories;
select plan(32);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a1', 'admin@test.local');
insert into public.admins (user_id) values ('00000000-0000-0000-0000-0000000000a1');
insert into public.employees (id, name) values
  ('00000000-0000-0000-0000-0000000000e1', 'Ana'), ('00000000-0000-0000-0000-0000000000e2', 'Bia');
insert into public.devices (id, employee_id, name, token_hash) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000e1', 'Mac', private.hash_token('good'));
update public.settings set time_zone = 'America/Sao_Paulo', upload_interval_minutes = 20;

-- 02:00 UTC yesterday is 23:00 the day before in Sao Paulo (UTC-3).
create function pg_temp.at(p interval) returns timestamptz language sql as
  $$ select (date_trunc('day', now() at time zone 'UTC') - interval '1 day' + p) at time zone 'UTC' $$;
create function pg_temp.seg(n int, app text, state text, a interval, b interval) returns jsonb language sql as
  $$ select jsonb_build_object('id', '10000000-0000-0000-0000-00000000000' || n, 'app_id', app, 'app_name', app,
       'state', state, 'started_at', pg_temp.at(a), 'ended_at', pg_temp.at(b)) $$;
create temp table batch as select jsonb_build_array(
  pg_temp.seg(1, 'com.adobe.LightroomClassicCC7', 'active', '2:00', '2:05'),
  pg_temp.seg(2, 'com.adobe.Photoshop', 'active', '12:00', '12:04'),
  pg_temp.seg(3, 'com.apple.Safari', 'active', '12:04', '12:05'),
  pg_temp.seg(4, 'com.adobe.LightroomClassicCC7', 'processing', '12:05', '12:10'),
  pg_temp.seg(5, 'com.adobe.LightroomClassicCC7', 'idle', '12:10', '12:13')) as j;

select is(public.ingest('good', (select j from batch), '1.0'),
  '{"accepted":5,"duplicates":0,"rejected":0,"upload_interval_minutes":20}'::jsonb, 'first send stored');
select is(public.ingest('good', (select j from batch), '1.0'),
  '{"accepted":0,"duplicates":5,"rejected":0,"upload_interval_minutes":20}'::jsonb, 'second send ignored');
select is((select count(*)::int from public.segments), 5, 'no double counting');

select is(public.ingest('good', jsonb_build_array(
    '{"id":"nope"}'::jsonb, '"text"'::jsonb, 'null'::jsonb,
    pg_temp.seg(6, 'x', 'sleeping', '13:00', '13:01'),
    pg_temp.seg(6, 'x', 'active', '13:01', '13:00'),
    pg_temp.seg(6, 'x', 'active', '13:00', '15:00'),
    pg_temp.seg(6, 'x', 'active', '-2000:00', '-1999:59'),
    pg_temp.seg(6, 'x', 'active', '100:00', '100:01'),
    pg_temp.seg(7, 'com.apple.Safari', 'active', '13:00', '13:01'))) - 'upload_interval_minutes',
  '{"accepted":1,"duplicates":0,"rejected":8}'::jsonb, 'bad rows skipped, good row kept');
select throws_ok($$select public.ingest('good', '{}')$$, 'PT400', null, 'non-array refused');
select throws_ok($$select public.ingest('good', (select jsonb_agg(1) from generate_series(1, 501)))$$, 'PT400', null, 'oversized batch refused');
select isnt((select last_seen_at from public.devices), null, 'last seen updated');
select is((select agent_version from public.devices), '1.0', 'version kept when omitted');

update public.devices set employee_id = '00000000-0000-0000-0000-0000000000e2';
select is((select count(*)::int from public.segments where employee_id = '00000000-0000-0000-0000-0000000000e1'), 6, 'reassigning keeps history');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
create temp table s as select * from public.daily_summary((now() - interval '4 days')::date, (now() + interval '1 day')::date);
select is((select count(*)::int from s), 2, 'late-night work lands on the local day');
select results_eq('select lightroom, photoshop, other, processing, idle from s order by day',
  $$values (300::bigint,0::bigint,0::bigint,0::bigint,0::bigint), (0,240,120,300,180)$$, 'totals by category and state');
select is((select sum(screen)::int from s), 1140, 'segments without the new fields count as screen on');
select is((select sum(mouse)::int from s), 0, 'and as no mouse movement');
select is(public.ingest('good', jsonb_build_array(
    pg_temp.seg(8, 'm', 'active', '15:00', '15:01') || '{"mouse_seconds":45.5,"screen_on":true}',
    pg_temp.seg(9, 'm', 'processing', '15:01', '15:06') || '{"mouse_seconds":0,"screen_on":false}',
    '{"id":"10000000-0000-0000-0000-0000000000aa"}'::jsonb || (pg_temp.seg(0, 'm', 'active', '15:06', '15:07') - 'id') || '{"mouse_seconds":60.04}',
    pg_temp.seg(0, 'm', 'active', '15:07', '15:08') || '{"mouse_seconds":-5}')) - 'upload_interval_minutes',
  '{"accepted":3,"duplicates":0,"rejected":1}'::jsonb, 'mouse and screen fields accepted, negative refused');
select results_eq($$select sum(screen)::int, sum(mouse)::int from public.daily_summary((now() - interval '4 days')::date, now()::date)
    where employee_id = '00000000-0000-0000-0000-0000000000e2'$$, $$values (120, 106)$$, 'display off is not screen time; mouse time is capped');
insert into public.app_categories values ('com.apple.Safari', 'photoshop');
select is((select sum(photoshop)::int from public.daily_summary((now() - interval '4 days')::date, now()::date)), 360, 'category override applies');
select is((select seconds::int from public.top_apps('00000000-0000-0000-0000-0000000000e1', (now() - interval '4 days')::date, now()::date) limit 1), 300, 'top app');
select is((select count(*)::int from public.day_timeline('00000000-0000-0000-0000-0000000000e1', pg_temp.at('12:00')::date)), 5, 'timeline for one day');

-- Websites. Ana has the Mac again.
update public.devices set employee_id = '00000000-0000-0000-0000-0000000000e1';
delete from public.segments;
create function pg_temp.web(a interval, b interval, site text) returns jsonb language sql as
  $$ select pg_temp.seg(0, 'com.google.Chrome', 'active', a, b) || jsonb_build_object('id', gen_random_uuid(), 'site', site) $$;
select is(public.ingest('good', jsonb_build_array(
    pg_temp.web('16:00', '16:05', 'web.whatsapp.com'), pg_temp.web('16:05', '16:07', 'whatsapp.com'),
    pg_temp.web('16:07', '16:08', 'notwhatsapp.com'), pg_temp.web('16:08', '16:09', 'https://bank.example/account?id=1'),
    pg_temp.web('16:09', '16:10', 'bank.example/account'), pg_temp.web('16:10', '16:11', null),
    pg_temp.web('16:11', '16:12', repeat('a', 300)))) - 'upload_interval_minutes',
  '{"accepted":7,"duplicates":0,"rejected":0}'::jsonb, 'a bad site never loses the time');
select is((select array_agg(distinct site order by site) from public.segments where site is not null),
  array['notwhatsapp.com', 'web.whatsapp.com', 'whatsapp.com'], 'only plain site names are stored');
select results_eq($$select site, seconds::int from public.top_sites('00000000-0000-0000-0000-0000000000e1', (now() - interval '4 days')::date, now()::date) order by 2 desc$$,
  $$values ('WhatsApp', 420), (null, 240), ('notwhatsapp.com', 60)$$, 'subdomains share a name; the rest is unidentified');
insert into public.site_names values ('web.whatsapp.com', 'WhatsApp Web');
select results_eq('select site, name from public.known_sites()',
  $$values ('notwhatsapp.com', 'notwhatsapp.com'), ('web.whatsapp.com', 'WhatsApp Web'), ('whatsapp.com', 'WhatsApp')$$, 'the most specific name wins');
select is((select site from public.day_timeline('00000000-0000-0000-0000-0000000000e1', pg_temp.at('16:00')::date) limit 1), 'WhatsApp Web', 'the timeline names the site');
select is((select sum(other)::int from public.daily_summary((now() - interval '4 days')::date, now()::date)), 720, 'website time stays in other apps');

select throws_ok($$update public.settings set time_zone = 'Mars/Base'$$, '22023', null, 'bad time zone refused');
select throws_ok($$update public.settings set upload_interval_minutes = 1$$, '23514', null, 'interval limited');

-- Latest activity of each Mac.
select results_eq('select app_name, state, ended_at, last_active_at from public.latest_activity()',
  $$values ('com.google.Chrome', 'active', pg_temp.at('16:12'), pg_temp.at('16:12'))$$, 'latest activity of the Mac');
select public.ingest('good', jsonb_build_array(pg_temp.seg(1, 'com.adobe.Photoshop', 'idle', '16:12', '16:17')));
select results_eq('select app_name, state, ended_at, last_active_at from public.latest_activity()',
  $$values ('com.adobe.Photoshop', 'idle', pg_temp.at('16:17'), pg_temp.at('16:12'))$$, 'idle keeps the last active time');
update public.devices set employee_id = '00000000-0000-0000-0000-0000000000e2';
select results_eq('select app_name, last_active_at from public.latest_activity()',
  $$values (null::text, null::timestamptz)$$, 'a reassigned Mac does not show the previous person');
update public.devices set revoked_at = now();
select is((select count(*)::int from public.latest_activity()), 0, 'revoked Macs are left out');

-- Today and the 14 days before it are kept, in the studio time zone.
insert into public.segments (id, device_id, employee_id, app_id, app_name, state, started_at, ended_at)
  select gen_random_uuid(), d.id, d.employee_id, v.app, v.app, 'active', v.t, v.t + interval '1 minute'
  from public.devices d, (select ((now() at time zone 'America/Sao_Paulo')::date - 14)::timestamp at time zone 'America/Sao_Paulo') b(t),
    lateral (values ('old', b.t - interval '1 minute'), ('older', now() - interval '13 months'), ('kept', b.t)) v(app, t);
select private.purge_old_segments();
select is((select count(*)::int from public.segments where app_id in ('old', 'older')), 0, 'data older than 15 days purged');
select is((select count(*)::int from public.segments where app_id = 'kept'), 1, 'the oldest of the 15 days is kept whole');

select * from finish();
rollback;
