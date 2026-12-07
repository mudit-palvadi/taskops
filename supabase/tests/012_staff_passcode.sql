begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(26);

create temp table sp_ids (
  team_uid uuid,
  vol_a_uid uuid,
  vol_b_uid uuid,
  admin_uid uuid,
  event_id uuid,
  team_id uuid,
  station_a uuid,
  station_b uuid,
  zone_id uuid,
  task_a uuid,
  task_b uuid,
  session_id uuid,
  claim_id uuid
) on commit drop;

insert into sp_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'passcode-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'passcode-vol-a@taskops.test',
  extensions.crypt('VolA-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'passcode-vol-b@taskops.test',
  extensions.crypt('VolB-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'passcode-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
);

update sp_ids
set team_uid = (
      select id from auth.users where email = 'passcode-team@taskops.test'
    ),
    vol_a_uid = (
      select id from auth.users where email = 'passcode-vol-a@taskops.test'
    ),
    vol_b_uid = (
      select id from auth.users where email = 'passcode-vol-b@taskops.test'
    ),
    admin_uid = (
      select id from auth.users where email = 'passcode-admin@taskops.test'
    );

insert into public.events (name, phase, starts_at, timezone)
values ('Passcode Test', 'live', now() + interval '1 hour', 'UTC')
returning id;

update sp_ids
set event_id = (select id from public.events where name = 'Passcode Test');

insert into public.game_config (event_id, key, value)
select event_id, 'staff_passcode_interval_s', '300'::jsonb from sp_ids
union all
select event_id, 'staff_passcode_digits', '6'::jsonb from sp_ids
union all
select event_id, 'staff_passcode_grace_s', '30'::jsonb from sp_ids
union all
select event_id, 'staff_passcode_attempts_per_minute', '10'::jsonb from sp_ids;

insert into public.stations (event_id, name, geom)
select event_id, 'Station A',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from sp_ids
union all
select event_id, 'Station B',
       extensions.st_point(77.5956, 12.9726)::extensions.geography
from sp_ids;

update sp_ids
set station_a = (select id from public.stations where name = 'Station A'),
    station_b = (select id from public.stations where name = 'Station B');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from sp_ids;

update sp_ids
set zone_id = (select id from public.zones where label = 'A1');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m,
  gate_id
)
select event_id, zone_id, station_a, 'Task A', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50, null
from sp_ids;

update sp_ids
set task_a = (select id from public.tasks where riddle_md = 'Task A');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m,
  gate_id
)
select event_id, zone_id, station_b, 'Task B', 100,
       extensions.st_point(77.5956, 12.9726)::extensions.geography, 50, null
from sp_ids;

update sp_ids
set task_b = (select id from public.tasks where riddle_md = 'Task B');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Passcode Team', 'passcode team',
       'passcode-team@teams.taskops.example', team_uid, '#3FA9F5'
from sp_ids;

update sp_ids
set team_id = (select id from public.teams where name = 'Passcode Team');

insert into public.task_reveals (team_id, task_id)
select team_id, task_a from sp_ids
union all
select team_id, task_b from sp_ids;

insert into public.staff (auth_uid, role, station_id, display_name)
select vol_a_uid, 'volunteer'::public.staff_role, station_a, 'Volunteer A' from sp_ids
union all
select vol_b_uid, 'volunteer'::public.staff_role, station_b, 'Volunteer B' from sp_ids
union all
select admin_uid, 'admin'::public.staff_role, null, 'Passcode Admin' from sp_ids;

delete from public.rate_limits;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

create temp table open1 as
select public.rpc_open_riddle((select task_a from sp_ids)) as j;

update sp_ids
set session_id = (select (j ->> 'session_id')::uuid from open1);

-- codes -----------------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_a_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

create temp table code_a as
select public.rpc_staff_passcode() as j;

select isnt((select j ->> 'code' from code_a), null, 'volunteer A gets a code');
select is((select (j ->> 'interval_seconds')::int from code_a), 300,
  'the code interval is five minutes');
select ok((select (j ->> 'expires_at')::timestamptz from code_a) > now(),
  'the code expiry is in the future');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_b_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

create temp table code_b as
select public.rpc_staff_passcode() as j;

select isnt((select j ->> 'code' from code_b), null, 'volunteer B gets a code');
select isnt((select j ->> 'code' from code_b),
  (select j ->> 'code' from code_a), 'staff codes are distinct');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

create temp table code_admin as
select public.rpc_staff_passcode() as j;

select isnt((select j ->> 'code' from code_admin), null, 'the admin gets a code');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  'select public.rpc_staff_passcode()',
  'P0001', 'not_staff', 'a team account cannot read a staff code'
);

-- pause at the volunteer's station --------------------------------------
create temp table claim1 as
select public.rpc_complete_task((select session_id from sp_ids)) as j;

update sp_ids
set claim_id = (select (j ->> 'claim_id')::uuid from claim1);

create temp table pause1 as
select public.rpc_unlock_riddle(
  (select session_id from sp_ids),
  (select j ->> 'code' from code_a)
) as j;

select is((select j ->> 'state' from pause1), 'paused',
  'volunteer A pauses the riddle at their station');
select is((
  select state::text from public.riddle_sessions
  where id = (select session_id from sp_ids)
), 'paused', 'the session is paused');
select isnt((
  select voided_at from public.finish_claims
  where id = (select claim_id from sp_ids)
), null, 'the live claim is voided');
select is((
  select actor_uid from public.audit_log
  where action = 'riddle.paused'
    and payload ->> 'session_id' = (select session_id from sp_ids)::text
  order by id desc limit 1
), (select vol_a_uid from sp_ids), 'the pause is attributed to volunteer A');
select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from sp_ids)
    and topic = 'ev:' || (select event_id from sp_ids)::text
      || ':team:' || (select team_id from sp_ids)::text
    and payload ->> 'kind' = 'session.paused'
), 1, 'the team is told the session paused');

-- resume, wrong station, admin -----------------------------------------
create temp table open2 as
select public.rpc_open_riddle((select task_a from sp_ids)) as j;

select is((select j ->> 'session_id' from open2),
  (select session_id from sp_ids)::text, 'the session resumes');

select is((
  select public.rpc_unlock_riddle(
    (select session_id from sp_ids), '000000'
  ) ->> 'error'
), 'invalid_passcode', 'a wrong code is refused');

select is((
  select public.rpc_unlock_riddle(
    (select session_id from sp_ids),
    (select j ->> 'code' from code_b)
  ) ->> 'error'
), 'station_mismatch', 'a volunteer code is refused outside their station');

create temp table pause2 as
select public.rpc_unlock_riddle(
  (select session_id from sp_ids),
  (select j ->> 'code' from code_admin)
) as j;

select is((select j ->> 'state' from pause2), 'paused',
  'the admin code works at any station');

-- grace and expiry ------------------------------------------------------
create temp table open3 as
select public.rpc_open_riddle((select task_a from sp_ids)) as j;

update public.staff_passcodes
set expires_at = pg_catalog.now() - interval '10 seconds'
where staff_id = (select id from public.staff where display_name = 'Volunteer A')
  and event_id = (select event_id from sp_ids);

create temp table pause3 as
select public.rpc_unlock_riddle(
  (select session_id from sp_ids),
  (select j ->> 'code' from code_a)
) as j;

select is((select j ->> 'state' from pause3), 'paused',
  'the previous code is accepted inside the grace window');

create temp table open4 as
select public.rpc_open_riddle((select task_a from sp_ids)) as j;

update public.staff_passcodes
set expires_at = pg_catalog.now() - interval '60 seconds'
where staff_id = (select id from public.staff where display_name = 'Volunteer A')
  and event_id = (select event_id from sp_ids);

select is((
  select public.rpc_unlock_riddle(
    (select session_id from sp_ids),
    (select j ->> 'code' from code_a)
  ) ->> 'error'
), 'invalid_passcode', 'a code outside the grace window is refused');

-- rate limit ------------------------------------------------------------
update public.game_config
set value = '1'::jsonb
where event_id = (select event_id from sp_ids)
  and key = 'staff_passcode_attempts_per_minute';

delete from public.rate_limits;

create temp table open5 as
select public.rpc_open_riddle((select task_a from sp_ids)) as j;

select is((
  select public.rpc_unlock_riddle(
    (select session_id from sp_ids), '000000'
  ) ->> 'error'
), 'invalid_passcode', 'the first attempt is checked');

select is((
  select public.rpc_unlock_riddle(
    (select session_id from sp_ids), '000000'
  ) ->> 'error'
), 'rate_limited', 'the next attempt is rate limited');

-- force rotation --------------------------------------------------------
update public.game_config
set value = '10'::jsonb
where event_id = (select event_id from sp_ids)
  and key = 'staff_passcode_attempts_per_minute';

delete from public.rate_limits;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

create temp table rotate as
select public.rpc_admin_rotate_passcode() as j;

select is((
  select staff_passcode_epoch from public.events
  where id = (select event_id from sp_ids)
), (select (j ->> 'epoch')::int from rotate), 'the event epoch advanced');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_a_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

create temp table code_a2 as
select public.rpc_staff_passcode() as j;

select isnt((select j ->> 'code' from code_a2),
  (select j ->> 'code' from code_a), 'the volunteer code rotated');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from sp_ids), 'role', 'authenticated')::text,
  true
);

select is((
  select public.rpc_unlock_riddle(
    (select session_id from sp_ids),
    (select j ->> 'code' from code_a)
  ) ->> 'error'
), 'invalid_passcode', 'the old code is refused after a force rotation');

create temp table pause4 as
select public.rpc_unlock_riddle(
  (select session_id from sp_ids),
  (select j ->> 'code' from code_a2)
) as j;

select is((select j ->> 'state' from pause4), 'paused',
  'the new volunteer code pauses the riddle');

select is((
  select count(*)::int from public.audit_log
  where action = 'admin.rotate_passcode'
    and payload ->> 'event_id' = (select event_id from sp_ids)::text
), 1, 'the force rotation is audited');

select ok((
  select count(*) from public.broadcast_outbox
  where event_id = (select event_id from sp_ids)
    and topic = 'ev:' || (select event_id from sp_ids)::text || ':staff'
    and payload ->> 'kind' = 'passcode.rotated'
) >= 1, 'the staff topic is told the code rotated');

select * from finish();
rollback;
