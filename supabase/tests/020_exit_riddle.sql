begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(25);

create temp table ex_ids (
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
  session_a uuid,
  claim_a uuid,
  session_b uuid,
  claim_b uuid
) on commit drop;

insert into ex_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'exit-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'exit-vol-a@taskops.test',
  extensions.crypt('VolA-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'exit-vol-b@taskops.test',
  extensions.crypt('VolB-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'exit-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
);

update ex_ids
set team_uid = (select id from auth.users where email = 'exit-team@taskops.test'),
    vol_a_uid = (select id from auth.users where email = 'exit-vol-a@taskops.test'),
    vol_b_uid = (select id from auth.users where email = 'exit-vol-b@taskops.test'),
    admin_uid = (select id from auth.users where email = 'exit-admin@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Exit Passcode Test', 'live', now() + interval '1 hour', 'UTC');

update ex_ids
set event_id = (select id from public.events where name = 'Exit Passcode Test');

insert into public.game_config (event_id, key, value)
select event_id, 'staff_passcode_interval_s', '300'::jsonb from ex_ids
union all
select event_id, 'staff_passcode_digits', '6'::jsonb from ex_ids
union all
select event_id, 'staff_passcode_grace_s', '30'::jsonb from ex_ids
union all
select event_id, 'staff_passcode_attempts_per_minute', '10'::jsonb from ex_ids;

insert into public.stations (event_id, name, geom)
select event_id, 'Exit Station A',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from ex_ids
union all
select event_id, 'Exit Station B',
       extensions.st_point(77.5956, 12.9726)::extensions.geography
from ex_ids;

update ex_ids
set station_a = (select id from public.stations where name = 'Exit Station A'),
    station_b = (select id from public.stations where name = 'Exit Station B');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'Exit Zone',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from ex_ids;

update ex_ids
set zone_id = (select id from public.zones where label = 'Exit Zone');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m,
  gate_id
)
select event_id, zone_id, station_a, 'Exit Task A', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50, null
from ex_ids
union all
select event_id, zone_id, station_b, 'Exit Task B', 100,
       extensions.st_point(77.5956, 12.9726)::extensions.geography, 50, null
from ex_ids;

update ex_ids
set task_a = (select id from public.tasks where riddle_md = 'Exit Task A'),
    task_b = (select id from public.tasks where riddle_md = 'Exit Task B');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Exit Team', 'exit team',
       'exit-team@teams.taskops.example', team_uid, '#3FA9F5'
from ex_ids;

update ex_ids
set team_id = (select id from public.teams where name = 'Exit Team');

insert into public.task_reveals (team_id, task_id)
select team_id, task_a from ex_ids
union all
select team_id, task_b from ex_ids;

insert into public.staff (auth_uid, role, station_id, display_name)
select vol_a_uid, 'volunteer'::public.staff_role, station_a, 'Exit Volunteer A' from ex_ids
union all
select vol_b_uid, 'volunteer'::public.staff_role, station_b, 'Exit Volunteer B' from ex_ids
union all
select admin_uid, 'admin'::public.staff_role, null, 'Exit Admin' from ex_ids;

delete from public.rate_limits;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from ex_ids), 'role', 'authenticated')::text,
  true
);

create temp table ex_open_a as
select public.rpc_open_riddle((select task_a from ex_ids)) as j;

update ex_ids
set session_a = (select (j ->> 'session_id')::uuid from ex_open_a);

select isnt((select session_a from ex_ids), null, 'task A opens a session');

create temp table ex_claim_a as
select public.rpc_complete_task((select session_a from ex_ids)) as j;

update ex_ids
set claim_a = (select (j ->> 'claim_id')::uuid from ex_claim_a);

select isnt((select claim_a from ex_ids), null, 'task A creates a live claim');

-- passcodes --------------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_a_uid from ex_ids), 'role', 'authenticated')::text,
  true
);
create temp table ex_code_a as
select public.rpc_staff_passcode() as j;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_b_uid from ex_ids), 'role', 'authenticated')::text,
  true
);
create temp table ex_code_b as
select public.rpc_staff_passcode() as j;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from ex_ids), 'role', 'authenticated')::text,
  true
);
create temp table ex_code_admin as
select public.rpc_staff_passcode() as j;

select isnt((select j ->> 'code' from ex_code_a), null, 'volunteer A gets a code');
select isnt((select j ->> 'code' from ex_code_b), null, 'volunteer B gets a code');
select isnt((select j ->> 'code' from ex_code_admin), null, 'the admin gets a code');

-- station-scoped pause is unchanged --------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from ex_ids), 'role', 'authenticated')::text,
  true
);

select is((
  select public.rpc_unlock_riddle(
    (select session_a from ex_ids),
    (select j ->> 'code' from ex_code_b)
  ) ->> 'error'
), 'station_mismatch', 'the station pause still rejects another station');

-- any volunteer can exit -------------------------------------------------
select is((
  select public.rpc_exit_riddle(
    (select session_a from ex_ids),
    '000000'
  ) ->> 'error'
), 'invalid_passcode', 'a wrong exit code is refused');

select is((
  select state::text from public.riddle_sessions
  where id = (select session_a from ex_ids)
), 'active', 'a wrong exit code leaves the session active');

create temp table ex_exit_a as
select public.rpc_exit_riddle(
  (select session_a from ex_ids),
  (select j ->> 'code' from ex_code_b)
) as j;

select is((select j ->> 'state' from ex_exit_a), 'paused',
  'any volunteer code exits the riddle');
select is((
  select state::text from public.riddle_sessions
  where id = (select session_a from ex_ids)
), 'paused', 'the exited session is paused');
select isnt((
  select voided_at from public.finish_claims
  where id = (select claim_a from ex_ids)
), null, 'the live claim is voided');
select is((
  select actor_uid from public.audit_log
  where action = 'riddle.exited'
    and payload ->> 'session_id' = (select session_a from ex_ids)::text
  order by id desc limit 1
), (select vol_b_uid from ex_ids), 'the exit is attributed to the code owner');
select is((
  select payload ->> 'staff_station_id' from public.audit_log
  where action = 'riddle.exited'
    and payload ->> 'session_id' = (select session_a from ex_ids)::text
  order by id desc limit 1
), (select station_b from ex_ids)::text, 'the audit records the volunteer station');
select is((
  select payload ->> 'station_id' from public.audit_log
  where action = 'riddle.exited'
    and payload ->> 'session_id' = (select session_a from ex_ids)::text
  order by id desc limit 1
), (select station_a from ex_ids)::text, 'the audit records the task station');
select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from ex_ids)
    and topic = 'ev:' || (select event_id from ex_ids)::text
      || ':team:' || (select team_id from ex_ids)::text
    and payload ->> 'kind' = 'session.paused'
    and payload ->> 'reason' = 'exit'
), 1, 'the team is told the riddle was exited');
select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from ex_ids)
    and topic = 'ev:' || (select event_id from ex_ids)::text || ':staff'
    and payload ->> 'kind' = 'session.paused'
    and payload ->> 'reason' = 'exit'
), 1, 'the staff topic is told the riddle was exited');

select is((
  select count(*)::int from public.checkins
  where team_id = (select team_id from ex_ids)
), 0, 'exiting does not create a check-in');
select is((
  select count(*)::int from public.score_ledger
  where team_id = (select team_id from ex_ids)
), 0, 'exiting does not award points');

-- another riddle can be opened while A is paused -------------------------
create temp table ex_open_b as
select public.rpc_open_riddle((select task_b from ex_ids)) as j;

update ex_ids
set session_b = (select (j ->> 'session_id')::uuid from ex_open_b);

select isnt((select session_b from ex_ids), (select session_a from ex_ids),
  'a different riddle opens while A is paused');

create temp table ex_claim_b as
select public.rpc_complete_task((select session_b from ex_ids)) as j;

update ex_ids
set claim_b = (select (j ->> 'claim_id')::uuid from ex_claim_b);

select isnt((select claim_b from ex_ids), null, 'the second riddle creates a claim');

-- the admin code also exits at any station -------------------------------
create temp table ex_exit_b as
select public.rpc_exit_riddle(
  (select session_b from ex_ids),
  (select j ->> 'code' from ex_code_admin)
) as j;

select is((select j ->> 'state' from ex_exit_b), 'paused',
  'the admin code exits the second riddle');
select isnt((
  select voided_at from public.finish_claims
  where id = (select claim_b from ex_ids)
), null, 'the second live claim is voided');

-- reopening A resumes the original session -------------------------------
create temp table ex_open_a2 as
select public.rpc_open_riddle((select task_a from ex_ids)) as j;

select is((select j ->> 'session_id' from ex_open_a2),
  (select session_a from ex_ids)::text, 'reopening A resumes the paused session');

create temp table ex_exit_a2 as
select public.rpc_exit_riddle(
  (select session_a from ex_ids),
  (select j ->> 'code' from ex_code_b)
) as j;

select is((select j ->> 'state' from ex_exit_a2), 'paused',
  'the resumed session can be exited again');

select throws_ok(
  format(
    'select public.rpc_exit_riddle(%L, %L)',
    (select session_a from ex_ids),
    (select j ->> 'code' from ex_code_b)
  ),
  'P0001', 'session_not_active', 'exiting a paused session is refused'
);

select * from finish();
rollback;
