begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(29);

create temp table ses_ids (
  team_uid uuid,
  staff_uid uuid,
  event_id uuid,
  team_id uuid,
  station_id uuid,
  zone_id uuid,
  task1 uuid,
  task2 uuid
) on commit drop;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'session-team@taskops.test',
  extensions.crypt('Session-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'session-volunteer@taskops.test',
  extensions.crypt('Volunteer-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
);

insert into ses_ids (team_uid, staff_uid)
select
  (select id from auth.users where email = 'session-team@taskops.test'),
  (select id from auth.users where email = 'session-volunteer@taskops.test');

insert into public.events (name, phase, starts_at, timezone, event_passcode_hash)
select 'Session Test', 'live', now(), 'Asia/Kolkata',
       extensions.crypt('secret', extensions.gen_salt('bf'))
returning id;

update ses_ids set event_id = (select id from public.events where name = 'Session Test');

insert into public.game_config (event_id, key, value)
select event_id, 'staff_passcode_interval_s', '300'::jsonb from ses_ids
union all
select event_id, 'staff_passcode_digits', '6'::jsonb from ses_ids
union all
select event_id, 'staff_passcode_grace_s', '30'::jsonb from ses_ids
union all
select event_id, 'staff_passcode_attempts_per_minute', '10'::jsonb from ses_ids
union all
select event_id, 'task_energy_reward', '50'::jsonb from ses_ids;

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Session Team', 'session team',
       'session-team@teams.taskops.example', team_uid, '#3FA9F5'
from ses_ids;

update ses_ids set team_id = (select id from public.teams where name = 'Session Team');

insert into public.stations (event_id, name, geom)
select event_id, 'Session Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from ses_ids;

update ses_ids set station_id = (select id from public.stations where name = 'Session Station');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from ses_ids;

update ses_ids set zone_id = (select id from public.zones where label = 'A1');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m,
  gate_id
)
select event_id, zone_id, station_id, 'Task one', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50, null
from ses_ids;

update ses_ids set task1 = (select id from public.tasks where riddle_md = 'Task one');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m,
  gate_id
)
select event_id, zone_id, station_id, 'Task two', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50, null
from ses_ids;

update ses_ids set task2 = (select id from public.tasks where riddle_md = 'Task two');

insert into public.task_reveals (team_id, task_id)
select team_id, task1 from ses_ids
union all
select team_id, task2 from ses_ids;

insert into public.staff (auth_uid, role, station_id, display_name)
select staff_uid, 'volunteer', station_id, 'Session Volunteer' from ses_ids;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select staff_uid from ses_ids), 'role', 'authenticated')::text,
  true
);

create temp table staff_pass as
select public.rpc_staff_passcode() as j;

select isnt((select j ->> 'code' from staff_pass), null, 'issues a staff passcode');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from ses_ids), 'role', 'authenticated')::text,
  true
);

-- open ------------------------------------------------------------------
create temp table open1 as
select public.rpc_open_riddle((select task1 from ses_ids)) as j;

select is((select j ->> 'state' from open1), 'active', 'opens an active session');

select is((
  select count(*)::int from public.riddle_intervals
  where session_id = ((select j ->> 'session_id' from open1)::uuid)
), 1, 'starts one interval');

select throws_ok(
  format('select public.rpc_open_riddle(%L)', (select task2 from ses_ids)),
  'P0001', 'another_session_active', 'refuses a second active session'
);

-- passcode --------------------------------------------------------------
select is((
  select public.rpc_unlock_riddle(
    (select j ->> 'session_id' from open1)::uuid, 'wrong'
  ) ->> 'error'
), 'invalid_passcode', 'rejects a wrong passcode');

create temp table unlock1 as
select public.rpc_unlock_riddle(
  (select j ->> 'session_id' from open1)::uuid,
  (select j ->> 'code' from staff_pass)
) as j;

select is((select j ->> 'state' from unlock1), 'paused', 'pauses the session');

select is((
  select count(*)::int from public.riddle_intervals
  where session_id = ((select j ->> 'session_id' from open1)::uuid)
    and ended_at is null
), 0, 'closes the interval on pause');

-- resume ----------------------------------------------------------------
create temp table open2 as
select public.rpc_open_riddle((select task1 from ses_ids)) as j;

select is((select j ->> 'session_id' from open2),
  (select j ->> 'session_id' from open1), 'resumes the same session');

select is((
  select count(*)::int from public.riddle_intervals
  where session_id = ((select j ->> 'session_id' from open1)::uuid)
), 2, 'starts a second interval on resume');

-- simulate eleven minutes on the open interval only ---------------------
update public.riddle_intervals
set started_at = started_at - interval '11 minutes'
where session_id = ((select j ->> 'session_id' from open1)::uuid)
  and ended_at is null;

-- complete and cancel ---------------------------------------------------
create temp table claim1 as
select public.rpc_complete_task((select j ->> 'session_id' from open1)::uuid) as j;

select isnt((select j ->> 'code' from claim1), null, 'creates a claim code');

select public.rpc_cancel_claim((select (j ->> 'claim_id')::uuid from claim1));

select isnt((
  select voided_at from public.finish_claims
  where id = ((select j ->> 'claim_id' from claim1)::uuid)
), null, 'cancel voids the claim');

create temp table claim2 as
select public.rpc_complete_task((select j ->> 'session_id' from open1)::uuid) as j;

select is((
  select count(*)::int from public.finish_claims
  where session_id = ((select j ->> 'session_id' from open1)::uuid)
    and voided_at is null and redeemed_at is null
), 1, 'a new claim replaces the voided one');

-- staff lookup and redeem ----------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select staff_uid from ses_ids), 'role', 'authenticated')::text,
  true
);

create temp table lookup as
select public.rpc_claim_lookup((select j ->> 'code' from claim2)) as j;

select is((select j ->> 'state' from lookup), 'live', 'lookup finds a live claim');

select ok((select (j ->> 'elapsed_seconds')::int from lookup) >= 600,
  'lookup reports at least ten minutes');

create temp table redeem1 as
select public.rpc_redeem_claim(
  (select (j ->> 'claim_id')::uuid from claim2), 'good', 20
) as j;

select is((select (j ->> 'total')::int from redeem1), 100,
  'awards base 100 at 0.8 plus 20 volunteer points');

select is((select (j ->> 'energy_awarded')::int from redeem1), 50,
  'the task awards energy');

select is((select (j ->> 'energy')::int from redeem1), 50,
  'the team energy is returned');

select is((
  select energy_cached from public.teams
  where id = (select team_id from ses_ids)
), 50, 'the energy cache is updated');

create temp table redeem2 as
select public.rpc_redeem_claim(
  (select (j ->> 'claim_id')::uuid from claim2), 'good', 20
) as j;

select is((select j ->> 'checkin_id' from redeem2),
  (select j ->> 'checkin_id' from redeem1), 'a second redeem returns the same award');

select is((select (j ->> 'energy')::int from redeem2), 50,
  'a retry does not double the energy');

select is((
  select count(*)::int from public.checkins
  where team_id = (select team_id from ses_ids)
), 1, 'one check-in exists');

select is((
  select count(*)::int from public.score_ledger
  where team_id = (select team_id from ses_ids)
), 1, 'one ledger entry exists');

select is((
  select points_cached from public.teams
  where id = (select team_id from ses_ids)
), 100, 'team points are updated once');

select is((
  select state::text from public.riddle_sessions
  where id = ((select j ->> 'session_id' from open1)::uuid)
), 'finished', 'the session is finished');

-- phase gates ------------------------------------------------------------
update public.events set phase = 'lobby'
where id = (select event_id from ses_ids);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from ses_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_open_riddle(%L)', (select task2 from ses_ids)),
  'P0001', 'event_not_live', 'no riddle before the event is live'
);

update public.events set phase = 'live'
where id = (select event_id from ses_ids);

create temp table open3 as
select public.rpc_open_riddle((select task2 from ses_ids)) as j;

create temp table claim3 as
select public.rpc_complete_task((select j ->> 'session_id' from open3)::uuid) as j;

update public.events set phase = 'frozen'
where id = (select event_id from ses_ids);

select throws_ok(
  format('select public.rpc_complete_task(%L)',
    (select j ->> 'session_id' from open3)::uuid),
  'P0001', 'event_not_live', 'no new claim after the freeze'
);

update public.riddle_sessions set state = 'paused'
where id = ((select j ->> 'session_id' from open3)::uuid);

select throws_ok(
  format('select public.rpc_open_riddle(%L)', (select task2 from ses_ids)),
  'P0001', 'event_not_live', 'no resume after the freeze'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select staff_uid from ses_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_redeem_claim(%L, %L, %s)',
    (select j ->> 'claim_id' from claim3)::uuid, 'good', 0),
  'P0001', 'event_not_live', 'no award after the freeze'
);

select is((
  select count(*)::int from public.checkins
  where team_id = (select team_id from ses_ids)
    and task_id = (select task2 from ses_ids)
), 0, 'the frozen claim wrote no check-in');

select * from finish();
rollback;
