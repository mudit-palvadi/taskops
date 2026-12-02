begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(4);

create temp table gate_ids (
  team_uid uuid,
  event_id uuid,
  team_id uuid,
  task1 uuid,
  task2 uuid
) on commit drop;

insert into gate_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'gate-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update gate_ids
set team_uid = (select id from auth.users where email = 'gate-team@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Gate Test', 'live', now(), 'UTC')
returning id;

update gate_ids set event_id = (select id from public.events where name = 'Gate Test');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Gate Team', 'gate team', 'gate-team@teams.taskops.example',
       team_uid, '#3FA9F5'
from gate_ids;

update gate_ids set team_id = (select id from public.teams where name = 'Gate Team');

insert into public.stations (event_id, name, geom)
select event_id, 'Gate Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from gate_ids;

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'A1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from gate_ids;

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m, gate_id
)
select event_id,
  (select id from public.zones where label = 'A1'),
  (select id from public.stations where name = 'Gate Station'),
  'Gate Task One', 100,
  extensions.st_point(77.5946, 12.9716)::extensions.geography, 50, 'debug'
from gate_ids;

update gate_ids set task1 = (select id from public.tasks where riddle_md = 'Gate Task One');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m, gate_id
)
select event_id,
  (select id from public.zones where label = 'A1'),
  (select id from public.stations where name = 'Gate Station'),
  'Gate Task Two', 100,
  extensions.st_point(77.5946, 12.9716)::extensions.geography, 50, 'debug'
from gate_ids;

update gate_ids set task2 = (select id from public.tasks where riddle_md = 'Gate Task Two');

insert into public.task_reveals (team_id, task_id)
select team_id, task1 from gate_ids;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from gate_ids), 'role', 'authenticated')::text,
  true
);

create temp table gate1 as
select public.rpc_gate_passed((select task1 from gate_ids), 12) as j;

select is((
  select gate_passed_at is not null
  from public.task_reveals
  where team_id = (select team_id from gate_ids)
    and task_id = (select task1 from gate_ids)
), true, 'records the gate pass');

create temp table gate2 as
select public.rpc_gate_passed((select task1 from gate_ids), 99) as j;

select is(
  (select j ->> 'gate_passed_at' from gate2),
  (select j ->> 'gate_passed_at' from gate1),
  'a second pass keeps the original timestamp'
);

create temp table open1 as
select public.rpc_open_riddle((select task1 from gate_ids)) as j;

select is(
  (select j ->> 'state' from open1),
  'active', 'the riddle opens after the gate'
);

select throws_ok(
  format('select public.rpc_gate_passed(%L, 1)', (select task2 from gate_ids)),
  'P0001', 'task_not_revealed', 'an unrevealed task cannot pass a gate'
);

select * from finish();
rollback;
