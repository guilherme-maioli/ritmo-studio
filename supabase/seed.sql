-- LOCAL DEVELOPMENT ONLY: loaded by `supabase start` / `db reset`, never by `db push`.
-- Login: admin@ritmo.local / ritmo-local-only
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change, email_change_token_new)
  values ('00000000-0000-0000-0000-000000000000', '00000000-0000-0000-0000-0000000000aa', 'authenticated', 'authenticated',
    'admin@ritmo.local', extensions.crypt('ritmo-local-only', extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '');
insert into auth.identities (id, user_id, provider_id, provider, identity_data, created_at, updated_at, last_sign_in_at)
  values (gen_random_uuid(), '00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-0000000000aa', 'email',
    '{"sub":"00000000-0000-0000-0000-0000000000aa","email":"admin@ritmo.local"}', now(), now(), now());
insert into public.admins (user_id) values ('00000000-0000-0000-0000-0000000000aa');

insert into public.employees (id, name) values
  ('00000000-0000-0000-0000-000000000e01', 'Sample Ana'),
  ('00000000-0000-0000-0000-000000000e02', 'Sample Bruno'),
  ('00000000-0000-0000-0000-000000000e03', 'Sample Carla');
insert into public.devices (id, employee_id, name, token_hash, agent_version, last_seen_at) values
  ('00000000-0000-0000-0000-000000000d01', '00000000-0000-0000-0000-000000000e01', 'iMac 1', private.hash_token('local-test-token'), '1.0.0', now()),
  ('00000000-0000-0000-0000-000000000d02', '00000000-0000-0000-0000-000000000e02', 'iMac 2', private.hash_token('local-test-token-2'), '1.0.0', now() - interval '3 hours'),
  ('00000000-0000-0000-0000-000000000d03', '00000000-0000-0000-0000-000000000e03', 'MacBook', private.hash_token('local-test-token-3'), '1.0.0', now() - interval '4 days');

-- Weekdays, 09:00-13:00 and 14:00-18:00 UTC, in 5-minute segments, for the past 45 days.
select setseed(0.42);
insert into public.segments (id, device_id, employee_id, app_id, app_name, state, started_at, ended_at, mouse_seconds, screen_on, site)
select gen_random_uuid(), d.id, d.employee_id, a.app_id, a.app_name,
  case when r.idle < 0.12 then 'idle' when r.idle < 0.17 and a.app_id like 'com.adobe.%' then 'processing' else 'active' end,
  g.t, g.t + interval '5 minutes',
  case when r.idle < 0.17 then 0 else 60 + 180 * r.pick end, r.idle >= 0.03,
  case when a.app_id = 'com.google.Chrome' then
    (array['web.whatsapp.com', 'app.halora.example', 'instagram.com', null])[1 + floor(r.pick * 1000)::int % 4] end
from public.devices d
cross join generate_series(date_trunc('day', now()) - interval '45 days', now() - interval '10 minutes', interval '5 minutes') g(t)
cross join lateral (select random() as pick, random() as idle, d.id, g.t) r
cross join lateral (select * from (values
    ('com.adobe.LightroomClassicCC7', 'Adobe Lightroom Classic', 0.00, 0.55),
    ('com.adobe.Photoshop', 'Adobe Photoshop 2026', 0.55, 0.80),
    ('com.google.Chrome', 'Google Chrome', 0.80, 0.90),
    ('com.apple.finder', 'Finder', 0.90, 0.95),
    ('net.whatsapp.WhatsApp', 'WhatsApp', 0.95, 1.01)) v(app_id, app_name, lo, hi)
  where r.pick >= lo and r.pick < hi) a
where extract(isodow from g.t) < 6 and extract(hour from g.t) in (9,10,11,12,14,15,16,17)
  and (d.name <> 'MacBook' or g.t < now() - interval '4 days');
