begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(8);

-- fixtures ---------------------------------------------------------------
create temp table pos_ids (
  user_id uuid,
  team_id uuid,
  event_id uuid,
  zone_id uuid,
  station_id uuid,
  task_id uuid
) on commit drop;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'positions-test@taskops.test',
  extensions.crypt('Positions-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

insert into pos_ids (user_id)
select id from auth.users where email = 'positions-test@taskops.test';

insert into public.events (name, phase, starts_at, timezone)
select 'Positions Test', 'live', now(), 'Asia/Kolkata'
returning id;

update pos_ids set event_id = (select id from public.events where name = 'Positions Test');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Positions Team', 'positions team',
       'positions-team@teams.taskops.example', user_id, '#3FA9F5'
from pos_ids;

update pos_ids set team_id = (select id from public.teams where name = 'Positions Team');

insert into public.stations (event_id, name, geom)
select event_id, 'Positions Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from pos_ids;

update pos_ids set station_id = (select id from public.stations where name = 'Positions Station');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from pos_ids;

update pos_ids set zone_id = (select id from public.zones where label = 'A1');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id, zone_id, station_id, 'Find the red door.', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from pos_ids;

update pos_ids set task_id = (select id from public.tasks where riddle_md = 'Find the red door.');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select user_id from pos_ids), 'role', 'authenticated')::text,
  true
);

-- 170 m from the task, inside the zone: reveal, but not arrived -----------
create temp table pos_result as
select public.rpc_report_positions(
  '[{"lat":12.9716,"lng":77.5960,"accuracy_m":10}]'::jsonb
) as j;

select has_function('public', 'rpc_report_positions', array['jsonb'],
  'report positions exists');

select is((select (j ->> 'accepted')::int from pos_result), 1,
  'accepts the fix');

select is((select j ->> 'zone_id' from pos_result),
  (select zone_id::text from pos_ids), 'resolves the zone');

select is((
  select count(*)::int from public.task_reveals
  where team_id = (select team_id from pos_ids)
    and task_id = (select task_id from pos_ids)
), 1, 'reveals the task on zone entry');

select is((select zone_q from public.positions
           where team_id = (select team_id from pos_ids)), 0,
  'stores the resolved zone on the position');

select is(jsonb_array_length((select j -> 'arrived_task_ids' from pos_result)), 0,
  'does not arrive from 170 m');

-- at the task: arrival ----------------------------------------------------
create temp table pos_result2 as
select public.rpc_report_positions(
  '[{"lat":12.9716,"lng":77.5946,"accuracy_m":10}]'::jsonb
) as j;

select is(jsonb_array_length((select j -> 'arrived_task_ids' from pos_result2)), 1,
  'arrives inside the radius');

select is((select j -> 'arrived_task_ids' ->> 0 from pos_result2),
  (select task_id::text from pos_ids), 'returns the arrived task id');

select * from finish();
rollback;
