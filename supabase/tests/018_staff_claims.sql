begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(28);

create temp table sc_ids (
  team_uid uuid,
  vol_a_uid uuid,
  vol_b_uid uuid,
  admin_uid uuid,
  event_id uuid,
  team_id uuid,
  station_a uuid,
  station_b uuid,
  zone_a uuid,
  zone_b uuid,
  task_a uuid,
  task_b uuid,
  session_a uuid,
  session_b uuid,
  claim_a uuid,
  claim_b uuid
) on commit drop;

insert into sc_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'claims-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'claims-vol-a@taskops.test',
  extensions.crypt('VolA-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'claims-vol-b@taskops.test',
  extensions.crypt('VolB-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'claims-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
);

update sc_ids
set team_uid = (select id from auth.users where email = 'claims-team@taskops.test'),
    vol_a_uid = (select id from auth.users where email = 'claims-vol-a@taskops.test'),
    vol_b_uid = (select id from auth.users where email = 'claims-vol-b@taskops.test'),
    admin_uid = (select id from auth.users where email = 'claims-admin@taskops.test');

insert into public.events (name, phase, starts_at, ends_at, timezone)
values ('Staff Claims Test', 'live', now() + interval '1 hour',
        now() + interval '3 hours', 'UTC')
returning id;

update sc_ids
set event_id = (select id from public.events where name = 'Staff Claims Test');

insert into public.game_config (event_id, key, value)
select event_id, 'task_energy_reward', '50'::jsonb from sc_ids
union all
select event_id, 'staff_passcode_interval_s', '300'::jsonb from sc_ids
union all
select event_id, 'staff_passcode_digits', '6'::jsonb from sc_ids
union all
select event_id, 'staff_passcode_grace_s', '30'::jsonb from sc_ids
union all
select event_id, 'staff_passcode_attempts_per_minute', '10'::jsonb from sc_ids;

insert into public.stations (event_id, name, geom)
select event_id, 'Claims Station A',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from sc_ids
union all
select event_id, 'Claims Station B',
       extensions.st_point(77.5956, 12.9726)::extensions.geography
from sc_ids;

update sc_ids
set station_a = (select id from public.stations where name = 'Claims Station A'),
    station_b = (select id from public.stations where name = 'Claims Station B');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from sc_ids
union all
select event_id, 1, 0, 'B1',
  extensions.st_geomfromtext(
    'POLYGON((77.5950 12.9715, 77.5982 12.9715, 77.5982 12.9737, 77.5950 12.9737, 77.5950 12.9715))',
    4326
  ),
  extensions.st_point(77.5966, 12.9726)::extensions.geography
from sc_ids;

update sc_ids
set zone_a = (select id from public.zones where label = 'A1'),
    zone_b = (select id from public.zones where label = 'B1');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id, zone_a, station_a, 'Claims Task A', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from sc_ids
union all
select event_id, zone_b, station_b, 'Claims Task B', 100,
       extensions.st_point(77.5956, 12.9726)::extensions.geography, 50
from sc_ids;

update sc_ids
set task_a = (select id from public.tasks where riddle_md = 'Claims Task A'),
    task_b = (select id from public.tasks where riddle_md = 'Claims Task B');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Claims Team', 'claims team',
       'claims-team@teams.taskops.example', team_uid, '#3FA9F5'
from sc_ids;

update sc_ids
set team_id = (select id from public.teams where name = 'Claims Team');

insert into public.staff (auth_uid, role, station_id, display_name)
select vol_a_uid, 'volunteer'::public.staff_role, station_a, 'Claims Volunteer A' from sc_ids
union all
select vol_b_uid, 'volunteer'::public.staff_role, station_b, 'Claims Volunteer B' from sc_ids
union all
select admin_uid, 'admin'::public.staff_role, null, 'Claims Admin' from sc_ids;

insert into public.riddle_sessions (event_id, team_id, task_id, state, entered_at)
select event_id, team_id, task_a, 'active'::public.session_state,
       now() - interval '10 minutes'
from sc_ids;

update sc_ids
set session_a = (select id from public.riddle_sessions where task_id = (select task_a from sc_ids));

insert into public.riddle_intervals (session_id, started_at)
select session_a, now() - interval '10 minutes' from sc_ids;

insert into public.finish_claims (code, session_id, team_id, task_id, created_at)
select 'ABCDEF1234', session_a, team_id, task_a, now() from sc_ids;

update sc_ids
set claim_a = (select id from public.finish_claims where code = 'ABCDEF1234');

-- lookup by code and by scanned claim id --------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_a_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

create temp table lookup_code as
select public.rpc_claim_lookup(p_code => 'ABCDEF1234') as j;

create temp table lookup_id as
select public.rpc_claim_lookup(p_claim_id => (select claim_a from sc_ids)) as j;

select is((select j ->> 'state' from lookup_code), 'live',
  'lookup by code finds a live claim');

select is(
  (select (j ->> 'claim_id')::uuid from lookup_id),
  (select claim_a from sc_ids),
  'lookup by claim id returns the same claim'
);

select is(
  (select (j ->> 'event_id')::uuid from lookup_code),
  (select event_id from sc_ids),
  'lookup returns the event id'
);

select is((select j ->> 'event_phase' from lookup_code), 'live',
  'lookup returns the event phase');

select is(
  (select (j ->> 'time_mult')::numeric from lookup_code),
  0.8::numeric,
  'lookup returns the time multiplier'
);

select is(
  (select (j ->> 'rush_mult')::numeric from lookup_code),
  1.0::numeric,
  'lookup returns the rush multiplier'
);

select is(
  (select (j ->> 'projected_total')::integer from lookup_code),
  80,
  'lookup projects the base award'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_b_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_claim_lookup(p_claim_id => %L)',
    (select claim_a from sc_ids)),
  'P0001', 'station_mismatch',
  'a volunteer cannot look up another station''s claim by id'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

select is((select public.rpc_claim_lookup(
    p_claim_id => (select claim_a from sc_ids)) ->> 'state'),
  'live', 'an admin can look up any station''s claim');

-- input validation ------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_a_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  'select public.rpc_claim_lookup()',
  'P0001', 'invalid_input',
  'lookup requires a code or a claim id'
);

select throws_ok(
  format('select public.rpc_claim_lookup(p_code => %L, p_claim_id => %L)',
    'ABCDEF1234', (select claim_a from sc_ids)),
  'P0001', 'invalid_input',
  'lookup rejects both lookup keys together'
);

select throws_ok(
  format('select public.rpc_redeem_claim(%L, %L, -1)',
    (select claim_a from sc_ids), 'good'),
  'P0001', 'invalid_points',
  'negative volunteer points are rejected'
);

select throws_ok(
  format('select public.rpc_redeem_claim(%L, %L, 101)',
    (select claim_a from sc_ids), 'good'),
  'P0001', 'invalid_points',
  'volunteer points above the cap are rejected'
);

select throws_ok(
  format('select public.rpc_redeem_claim(%L, %L, 0)',
    (select claim_a from sc_ids), repeat('x', 121)),
  'P0001', 'invalid_quality',
  'over-long quality text is rejected'
);

-- redeem and idempotency -------------------------------------------------
create temp table redeem_a as
select public.rpc_redeem_claim(
  (select claim_a from sc_ids), '  good  ', 20
) as j;

select is((select (j ->> 'total')::integer from redeem_a), 100,
  'redeem awards the decayed base plus volunteer points');

select is((
  select quality from public.checkins
  where id = ((select j ->> 'checkin_id' from redeem_a)::uuid)
), 'good', 'quality text is trimmed');

create temp table redeem_a_retry as
select public.rpc_redeem_claim(
  (select claim_a from sc_ids), 'good', 20
) as j;

select is(
  (select j ->> 'checkin_id' from redeem_a_retry),
  (select j ->> 'checkin_id' from redeem_a),
  'a second redeem returns the existing award'
);

insert into public.zone_blackouts (event_id, zone_ids, starts_at, ends_at, reason)
select event_id, array[zone_a], now() - interval '1 minute',
       now() + interval '10 minutes', 'sabotage'
from sc_ids;

create temp table redeem_a_blocked_retry as
select public.rpc_redeem_claim(
  (select claim_a from sc_ids), 'good', 20
) as j;

select is(
  (select j ->> 'checkin_id' from redeem_a_blocked_retry),
  (select j ->> 'checkin_id' from redeem_a),
  'a replay still returns the award after a blackout starts'
);

-- admin at another station ----------------------------------------------
insert into public.riddle_sessions (event_id, team_id, task_id, state, entered_at)
select event_id, team_id, task_b, 'active'::public.session_state, now()
from sc_ids;

update sc_ids
set session_b = (select id from public.riddle_sessions where task_id = (select task_b from sc_ids));

insert into public.riddle_intervals (session_id, started_at)
select session_b, now() from sc_ids;

insert into public.finish_claims (code, session_id, team_id, task_id, created_at)
select 'BEEF123456', session_b, team_id, task_b, now() from sc_ids;

update sc_ids
set claim_b = (select id from public.finish_claims where code = 'BEEF123456');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

select is(
  (select public.rpc_claim_lookup(
    p_claim_id => (select claim_b from sc_ids)) ->> 'state'),
  'live', 'an admin can look up a second station''s claim'
);

select is((
  select (public.rpc_redeem_claim(
    (select claim_b from sc_ids), 'great', 0) ->> 'total')::integer
), 100, 'an admin can redeem at any station');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select vol_a_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_claim_lookup(p_claim_id => %L)',
    (select claim_b from sc_ids)),
  'P0001', 'station_mismatch',
  'a volunteer still cannot look up the second station''s claim'
);

-- passcode context -------------------------------------------------------
create temp table passcode_vol as
select public.rpc_staff_passcode() as j;

select is(
  (select (j ->> 'event_id')::uuid from passcode_vol),
  (select event_id from sc_ids),
  'the volunteer passcode carries the event id'
);

select is(
  (select j ->> 'event_name' from passcode_vol),
  'Staff Claims Test',
  'the volunteer passcode carries the event name'
);

select is(
  (select (j ->> 'interval_seconds')::integer from passcode_vol),
  300,
  'the volunteer passcode carries the interval'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sc_ids), 'role', 'authenticated')::text,
  true
);

create temp table passcode_admin as
select public.rpc_staff_passcode() as j;

select is(
  (select (j ->> 'event_id')::uuid from passcode_admin),
  (select event_id from sc_ids),
  'the admin passcode carries the event id'
);

select is(
  (select j ->> 'event_name' from passcode_admin),
  'Staff Claims Test',
  'the admin passcode carries the event name'
);

-- stale phase guard ------------------------------------------------------
select is(
  (select public.rpc_admin_set_phase(
    (select event_id from sc_ids), 'paused', 'test', 'live') ->> 'changed')::boolean,
  true,
  'an admin can change the phase with the expected current phase'
);

select throws_ok(
  format('select public.rpc_admin_set_phase(%L, %L, %L, %L)',
    (select event_id from sc_ids), 'rush', 'stale', 'live'),
  'P0001', 'phase_changed',
  'a stale expected phase is rejected'
);

select * from finish();

rollback;
