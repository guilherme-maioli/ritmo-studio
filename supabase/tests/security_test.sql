begin;
create extension if not exists pgtap with schema extensions;
-- Undone by the rollback at the end.
truncate public.segments, public.devices, public.employees, public.admins, public.app_categories;
select plan(32);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@test.local'),
  ('00000000-0000-0000-0000-0000000000b2', 'other@test.local');
insert into public.admins (user_id) values ('00000000-0000-0000-0000-0000000000a1');
insert into public.employees (id, name) values ('00000000-0000-0000-0000-0000000000e1', 'Ana');
insert into public.devices (id, employee_id, name, token_hash) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000e1', 'Mac', private.hash_token('good')),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000e1', 'Old', private.hash_token('revoked'));
update public.devices set revoked_at = now() where name = 'Old';

select is(
  (select array_agg(p.proname::text order by 1) from pg_proc p
    where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace)
      and has_function_privilege('anon', p.oid, 'execute')),
  array['ingest'], 'anonymous callers can run only ingest');
select is((select count(*)::int from pg_tables where schemaname = 'public' and not rowsecurity), 0, 'row security on every table');

set local role anon;
select throws_ok('select * from public.segments', '42501', null, 'anon cannot read segments');
select throws_ok('select * from public.devices', '42501', null, 'anon cannot read devices');
select throws_ok('insert into public.segments (id) values (gen_random_uuid())', '42501', null, 'anon cannot insert');
select throws_ok($$select * from public.daily_summary('2026-01-01','2026-01-02')$$, '42501', null, 'anon cannot run daily_summary');
select throws_ok($$select public.create_device('00000000-0000-0000-0000-0000000000e1','x')$$, '42501', null, 'anon cannot create a token');
select throws_ok($$select public.ingest('wrong', '[]')$$, 'PT403', null, 'wrong token rejected');
select throws_ok($$select public.ingest(null, '[]')$$, 'PT403', null, 'missing token rejected');
select throws_ok($$select public.ingest('revoked', '[]')$$, 'PT403', null, 'revoked token rejected');
select lives_ok($$select public.ingest('good', '[]')$$, 'good token accepted');

select throws_ok('select * from public.site_names', '42501', null, 'anon cannot read site names');
select throws_ok('select * from public.known_sites()', '42501', null, 'anon cannot list sites');
select throws_ok('select * from public.latest_activity()', '42501', null, 'anon cannot see the latest activity');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is((select count(*)::int from public.employees), 0, 'non-admin sees no employees');
select is((select count(*)::int from public.segments), 0, 'non-admin sees no segments');
select is((select count(*)::int from public.admins), 0, 'non-admin sees no admins');
select is((select count(*)::int from public.site_names), 0, 'non-admin sees no site names');
select throws_ok('select * from public.known_sites()', '42501', 'Admins only', 'non-admin cannot list sites');
select throws_ok('select * from public.latest_activity()', '42501', 'Admins only', 'non-admin cannot see the latest activity');
select throws_ok($$select * from public.top_sites('00000000-0000-0000-0000-0000000000e1','2026-01-01','2026-01-02')$$, '42501', 'Admins only', 'non-admin cannot run top_sites');
select throws_ok($$insert into public.employees (name) values ('x')$$, '42501', null, 'non-admin cannot add employees');
select throws_ok($$insert into public.admins values ('00000000-0000-0000-0000-0000000000b2')$$, '42501', null, 'nobody can self-promote');
select throws_ok($$select * from public.daily_summary('2026-01-01','2026-01-02')$$, '42501', 'Admins only', 'non-admin cannot run daily_summary');
select throws_ok($$select public.create_device('00000000-0000-0000-0000-0000000000e1','x')$$, '42501', 'Admins only', 'non-admin cannot create a token');

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select is((select count(*)::int from public.employees), 1, 'admin sees employees');
select is((select count(*)::int from public.latest_activity()), 1, 'admin sees the latest activity');
select throws_ok('select token_hash from public.devices', '42501', null, 'token hashes stay hidden even from the admin');
select is(length(public.create_device('00000000-0000-0000-0000-0000000000e1', 'New')), 64, 'admin gets a token');
select lives_ok($$insert into public.site_names values ('halora.example', 'Halora')$$, 'admin can name a site');
select throws_ok($$insert into public.site_names values ('https://halora.example/x', 'Halora')$$, '23514', null, 'a full address is not a site');
select throws_ok('delete from public.segments', '42501', null, 'admin cannot alter history');

select * from finish();
rollback;
