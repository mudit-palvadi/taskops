begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(15);

create temp table fog_ids (
  team1_uid uuid,
  team2_uid uuid,
  event_id uuid,
  team1_id uuid,
  team2_id uuid,
  zone_id uuid,
  zone2_id uuid,
  zone3_id uuid,
  task_id uuid
) on commit drop;

insert into fog_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'fog-team1@taskops.test',
  extensions.crypt('Fog-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'fog-team2@taskops.test',
  extensions.crypt('Fog-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update fog_ids
set team1_uid = (select id from auth.users where email = 'fog-team1@taskops.test'),
    team2_uid = (select id from auth.users where email = 'fog-team2@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Fog Test', 'live', now() + interval '1 hour', 'UTC');

update fog_ids
set event_id = (select id from public.events where name = 'Fog Test');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'Fog Zone',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705,77.5962 12.9705,77.5962 12.9727,77.5930 12.9727,77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from fog_ids;

update fog_ids
set zone_id = (select id from public.zones where label = 'Fog Zone');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 1, 0, 'Fog Zone 2',
  extensions.st_geomfromtext(
    'POLYGON((77.5963 12.9705,77.5995 12.9705,77.5995 12.9727,77.5963 12.9727,77.5963 12.9705))',
    4326
  ),
  extensions.st_point(77.5979, 12.9716)::extensions.geography
from fog_ids
union all
select event_id, 2, 0, 'Fog Zone 3',
  extensions.st_geomfromtext(
    'POLYGON((77.5996 12.9705,77.6028 12.9705,77.6028 12.9727,77.5996 12.9727,77.5996 12.9705))',
    4326
  ),
  extensions.st_point(77.6012, 12.9716)::extensions.geography
from fog_ids;

update fog_ids
set zone2_id = (select id from public.zones where label = 'Fog Zone 2'),
    zone3_id = (select id from public.zones where label = 'Fog Zone 3');

insert into public.stations (event_id, name, geom)
select event_id, 'Fog Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from fog_ids;

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id, zone_id,
       (select id from public.stations
        where event_id = (select event_id from fog_ids) limit 1),
       'Fog Task', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from fog_ids;

update fog_ids
set task_id = (select id from public.tasks where riddle_md = 'Fog Task');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Fog Team 1', 'fog team 1',
       'fog-team1@teams.taskops.example', team1_uid, '#3FA9F5'
from fog_ids
union all
select event_id, 'Fog Team 2', 'fog team 2',
       'fog-team2@teams.taskops.example', team2_uid, '#F5A623'
from fog_ids;

update fog_ids
set team1_id = (select id from public.teams where name = 'Fog Team 1'),
    team2_id = (select id from public.teams where name = 'Fog Team 2');

insert into public.task_reveals (team_id, task_id)
select team1_id, task_id from fog_ids;

select has_table('public', 'zone_visits', 'zone visits table exists');
select is((
  select relrowsecurity from pg_class
  where oid = 'public.zone_visits'::regclass
), true, 'zone visits has RLS enabled');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team1_uid from fog_ids), 'role', 'authenticated')::text,
  true
);

create temp table fog_snap1 as
select public.rpc_event_snapshot() as j;

select is((
  select (j -> 'zones' -> 0 ->> 'explored')::boolean from fog_snap1
), false, 'a new zone is unexplored');

select is((
  select (j -> 'zones' -> 0 ->> 'has_unread_riddle')::boolean from fog_snap1
), false, 'an unexplored zone does not reveal a riddle');

create temp table fog_report1 as
select public.rpc_report_positions(
  jsonb_build_array(jsonb_build_object('lat', 12.9716, 'lng', 77.5946))
) as j;

select is((select j ->> 'zone_id' from fog_report1),
  (select zone_id from fog_ids)::text, 'the position resolves the zone');

select is((
  select count(*)::int from public.zone_visits
  where team_id = (select team1_id from fog_ids)
    and zone_id = (select zone_id from fog_ids)
), 1, 'the visit is recorded once');

create temp table fog_snap2 as
select public.rpc_event_snapshot() as j;

select is((
  select (j -> 'zones' -> 0 ->> 'explored')::boolean from fog_snap2
), true, 'the visited zone becomes explored');

select is((
  select (j -> 'zones' -> 0 ->> 'has_unread_riddle')::boolean from fog_snap2
), true, 'the explored zone can show its unread riddle');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team2_uid from fog_ids), 'role', 'authenticated')::text,
  true
);

create temp table fog_snap3 as
select public.rpc_event_snapshot() as j;

select is((
  select (j -> 'zones' -> 0 ->> 'explored')::boolean from fog_snap3
), false, 'another team still sees the zone as unexplored');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team1_uid from fog_ids), 'role', 'authenticated')::text,
  true
);

create temp table fog_outside as
select public.rpc_report_positions(
  jsonb_build_array(jsonb_build_object('lat', 0, 'lng', 0))
) as j;

select is((select j ->> 'zone_id' from fog_outside), null,
  'a position outside every zone resolves no zone');

select is((
  select count(*)::int from public.zone_visits
  where team_id = (select team1_id from fog_ids)
), 1, 'an outside position does not add a visit');

select ok((
  select (j ? 'shop') and (j ? 'lootboxes') and (j ? 'leaderboard')
    and (j ? 'tasks') and (j ? 'meltdown')
  from fog_snap2
), 'the snapshot keeps the existing top-level keys');

create temp table fog_batch as
select public.rpc_report_positions(
  jsonb_build_array(
    jsonb_build_object('lat', 12.9716, 'lng', 77.5946),
    jsonb_build_object('lat', 12.9716, 'lng', 77.5980),
    jsonb_build_object('lat', 12.9716, 'lng', 77.6010)
  )
) as j;

select is((select j ->> 'zone_id' from fog_batch),
  (select zone3_id from fog_ids)::text, 'the last fix remains the current zone');

select is(jsonb_array_length((select j -> 'visited_zone_ids' from fog_batch)),
  2, 'a batch returns every newly visited zone');

select is((
  select count(*)::int from public.zone_visits
  where team_id = (select team1_id from fog_ids)
    and zone_id in (
      (select zone2_id from fog_ids),
      (select zone3_id from fog_ids)
    )
), 2, 'every zone crossed in a batch is recorded');

select * from finish();
rollback;
