begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(6);

create temp table read_ids (
  admin_uid uuid,
  team_uid uuid,
  beta_uid uuid,
  event_id uuid,
  alpha_id uuid,
  beta_id uuid
) on commit drop;

insert into read_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'reads-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'reads-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'reads-beta@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update read_ids
set admin_uid = (select id from auth.users where email = 'reads-admin@taskops.test'),
    team_uid = (select id from auth.users where email = 'reads-team@taskops.test'),
    beta_uid = (select id from auth.users where email = 'reads-beta@taskops.test');

insert into public.staff (auth_uid, role, display_name)
select admin_uid, 'admin', 'Reads Admin' from read_ids;

insert into public.events (name, phase, starts_at, timezone)
values ('Admin Reads Test', 'live', now(), 'UTC')
returning id;

update read_ids set event_id = (select id from public.events where name = 'Admin Reads Test');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Read Alpha', 'read alpha', 'read-alpha@teams.taskops.example',
       team_uid, '#3FA9F5'
from read_ids;

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Read Beta', 'read beta', 'read-beta@teams.taskops.example',
       beta_uid, '#F5A623'
from read_ids;

update read_ids
set alpha_id = (select id from public.teams where name = 'Read Alpha'),
    beta_id = (select id from public.teams where name = 'Read Beta');

update public.teams set points_cached = 120 where id = (select alpha_id from read_ids);
update public.teams set points_cached = 50 where id = (select beta_id from read_ids);

insert into public.stations (event_id, name, geom)
select event_id, 'Read Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from read_ids;

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from read_ids;

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id,
  (select id from public.zones where label = 'A1'),
  (select id from public.stations where name = 'Read Station'),
  'Read Task', 100,
  extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from read_ids;

insert into public.riddle_sessions (event_id, team_id, task_id, state)
select event_id, alpha_id,
  (select id from public.tasks where riddle_md = 'Read Task'),
  'finished'
from read_ids;

insert into public.checkins (
  event_id, team_id, task_id, station_id, session_id,
  elapsed_seconds, quality, volunteer_points, base_awarded, time_mult, rush_mult
)
select event_id, alpha_id,
  (select id from public.tasks where riddle_md = 'Read Task'),
  (select id from public.stations where name = 'Read Station'),
  (select id from public.riddle_sessions where task_id =
    (select id from public.tasks where riddle_md = 'Read Task')),
  600, 'good', 20, 100, 1.0, 1.0
from read_ids;

insert into public.audit_log (actor_uid, action, payload)
select null, 'admin.correct_points',
       jsonb_build_object('event_id', event_id, 'team_id', alpha_id)
from read_ids;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from read_ids), 'role', 'authenticated')::text,
  true
);

select is((
  select count(*)::int
  from jsonb_array_elements(public.rpc_admin_events()) e
  where e ->> 'name' = 'Admin Reads Test'
), 1, 'admin lists events');

select is(
  jsonb_array_length(public.rpc_admin_teams((select event_id from read_ids))),
  2, 'admin lists the event teams'
);

select is(
  public.rpc_admin_checkins((select event_id from read_ids)) -> 0 ->> 'total',
  '120', 'admin lists a check-in with its total'
);

select is(
  public.rpc_admin_standings((select event_id from read_ids)) -> 0 ->> 'name',
  'Read Alpha', 'admin standings are ranked and unmasked'
);

select ok((
  select exists (
    select 1
    from jsonb_array_elements(public.rpc_admin_audit(10)) a
    where a ->> 'action' = 'admin.correct_points'
  )
), 'admin lists audit rows');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from read_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  'select public.rpc_admin_events()',
  'P0001', 'not_admin', 'teams cannot use admin reads'
);

select * from finish();
rollback;
