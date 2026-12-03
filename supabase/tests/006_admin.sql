begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(14);

create temp table admin_ids (
  admin_uid uuid,
  team_uid uuid,
  event_id uuid,
  team_id uuid
) on commit drop;

insert into admin_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-test@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update admin_ids
set admin_uid = (select id from auth.users where email = 'admin-test@taskops.test'),
    team_uid = (select id from auth.users where email = 'admin-team@taskops.test');

insert into public.events (name, phase, timezone)
values ('Admin Test', 'lobby', 'UTC')
returning id;

update admin_ids set event_id = (select id from public.events where name = 'Admin Test');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Admin Team', 'admin team', 'admin-team@teams.taskops.example',
       team_uid, '#3FA9F5'
from admin_ids;

update admin_ids set team_id = (select id from public.teams where name = 'Admin Team');

insert into public.staff (auth_uid, role, display_name)
select admin_uid, 'admin', 'Test Admin' from admin_ids;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from admin_ids), 'role', 'authenticated')::text,
  true
);

create temp table phase1 as
select public.rpc_admin_set_phase(
  (select event_id from admin_ids), 'live', 'start'
) as j;

select is((
  select phase::text from public.events
  where id = (select event_id from admin_ids)
), 'live', 'admin moves the phase');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from admin_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_set_phase(%L, %L)',
    (select event_id from admin_ids), 'frozen'),
  'P0001', 'not_admin', 'teams cannot set the phase'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from admin_ids), 'role', 'authenticated')::text,
  true
);

create temp table correction as
select public.rpc_admin_correct_points(
  (select team_id from admin_ids), 50, 'make-up'
) as j;

select is((
  select points_cached from public.teams
  where id = (select team_id from admin_ids)
), 50, 'correction updates the cache');

select is((
  select delta from public.score_ledger
  where team_id = (select team_id from admin_ids)
), 50, 'correction writes the ledger');

select throws_ok(
  format('select public.rpc_admin_correct_points(%L, 1, %L)',
    (select team_id from admin_ids), '  '),
  'P0001', 'reason_required', 'corrections need a reason'
);

select public.rpc_admin_grant_imposter(
  (select team_id from admin_ids), 'test'
);

select ok((
  select is_imposter from public.teams
  where id = (select team_id from admin_ids)
), 'grant marks the imposter');

-- award void -------------------------------------------------------------
insert into public.stations (event_id, name, geom)
select event_id, 'Admin Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from admin_ids;

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from admin_ids;

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id,
  (select id from public.zones where label = 'A1'),
  (select id from public.stations where name = 'Admin Station'),
  'Admin Task', 100,
  extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from admin_ids;

insert into public.riddle_sessions (event_id, team_id, task_id, state)
select event_id, team_id,
  (select id from public.tasks where riddle_md = 'Admin Task'),
  'finished'
from admin_ids;

create temp table void_checkin (id uuid) on commit drop;

with inserted as (
  insert into public.checkins (
    event_id, team_id, task_id, station_id, session_id,
    elapsed_seconds, quality, volunteer_points, base_awarded, time_mult, rush_mult,
    energy_awarded
  )
  select event_id, team_id,
    (select id from public.tasks where riddle_md = 'Admin Task'),
    (select id from public.stations where name = 'Admin Station'),
    (select id from public.riddle_sessions where task_id =
      (select id from public.tasks where riddle_md = 'Admin Task')),
    600, 'good', 20, 100, 1.0, 1.0, 50
  from admin_ids
  returning id
)
insert into void_checkin select id from inserted;

insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
select team_id, 120, 'task_complete', 'checkins', (select id from void_checkin)
from admin_ids;

update public.teams
set points_cached = points_cached + 120
where id = (select team_id from admin_ids);

insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
select team_id, 50, 'task_energy', 'checkins', (select id from void_checkin)
from admin_ids;

update public.teams
set energy_cached = energy_cached + 50
where id = (select team_id from admin_ids);

create temp table void1 as
select public.rpc_admin_void_award(
  (select id from void_checkin), 'wrong station'
) as j;

select is((
  select points_cached from public.teams
  where id = (select team_id from admin_ids)
), 50, 'void reverses the cache');

select is((
  select delta from public.score_ledger
  where reason = 'admin_void'
    and ref_id = (select id from void_checkin)
), -120, 'void writes a negative ledger row');

select is((
  select delta from public.energy_ledger
  where reason = 'admin_void'
    and ref_id = (select id from void_checkin)
), -50, 'void reverses the energy');

select is((
  select energy_cached from public.teams
  where id = (select team_id from admin_ids)
), 0, 'void clears the energy cache');

create temp table void2 as
select public.rpc_admin_void_award(
  (select id from void_checkin), 'again'
) as j;

select is((select j ->> 'changed' from void2), 'false',
  'a second void is idempotent');

select is((
  select count(*)::int from public.checkins
  where id = (select id from void_checkin)
), 1, 'the check-in remains');

select is((
  select count(*)::int from public.audit_log where action like 'admin.%'
), 4, 'admin calls are audited');

select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from admin_ids)
), 5, 'phase, team, and award changes broadcast');

select * from finish();
rollback;
