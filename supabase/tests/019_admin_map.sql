begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(18);

create temp table am_ids (
  admin_uid uuid,
  team_uid uuid,
  event_id uuid,
  other_event uuid,
  team_id uuid,
  sabotage_id uuid,
  meltdown_id uuid
) on commit drop;

insert into am_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'am-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'am-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update am_ids
set admin_uid = (select id from auth.users where email = 'am-admin@taskops.test'),
    team_uid = (select id from auth.users where email = 'am-team@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Admin Map Test', 'live', now() - interval '21 minutes', 'UTC')
returning id;

update am_ids set event_id = (select id from public.events where name = 'Admin Map Test');

insert into public.events (name, phase, starts_at, timezone)
values ('Admin Map Empty', 'live', now() - interval '21 minutes', 'UTC')
returning id;

update am_ids set other_event = (select id from public.events where name = 'Admin Map Empty');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Map Team', 'map team', 'am-team@teams.taskops.example', team_uid, '#3FA9F5'
from am_ids;

update am_ids set team_id = (select id from public.teams where name = 'Map Team');

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null, 'Map Admin' from am_ids;

insert into public.zones (event_id, q, r, label, geom, center)
select
  event_id,
  1,
  1,
  'Z01',
  extensions.st_geomfromtext(
    'POLYGON((77.5940 12.9710, 77.5950 12.9710, 77.5950 12.9720, 77.5940 12.9720, 77.5940 12.9710))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from am_ids;

insert into public.stations (event_id, name, geom)
select event_id, 'Map Station',
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from am_ids;

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom,
  arrival_radius_m, gate_id
)
select
  am_ids.event_id,
  z.id,
  s.id,
  'Map riddle',
  100,
  extensions.st_point(77.5946, 12.9716)::extensions.geography,
  40,
  'map-gate'
from am_ids
join public.zones z on z.event_id = am_ids.event_id
join public.stations s on s.event_id = am_ids.event_id;

insert into public.lootboxes (event_id, zone_id, geom, tier, status)
select
  am_ids.event_id,
  z.id,
  extensions.st_point(77.5947, 12.9716)::extensions.geography,
  'rare',
  'available'
from am_ids
join public.zones z on z.event_id = am_ids.event_id;

insert into public.positions (
  team_id, geom, accuracy_m, heading_deg, speed_mps, source, updated_at
)
select
  team_id,
  extensions.st_point(77.5946, 12.9716)::extensions.geography,
  5, 90, 1.5, 'test', now()
from am_ids;

insert into public.sabotages (
  event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
)
select event_id, 'reactor', team_id, '{}'::uuid[], 'active',
  now() - interval '1 minute', now() + interval '8 minutes'
from am_ids
returning id;

update am_ids
set sabotage_id = (select id from public.sabotages where event_id = (select event_id from am_ids));

insert into public.meltdowns (sabotage_id, started_at, expires_at, state, penalty_pct)
select sabotage_id, now() - interval '1 minute', now() + interval '8 minutes', 'active', 10
from am_ids
returning id;

update am_ids
set meltdown_id = (select id from public.meltdowns where sabotage_id = (select sabotage_id from am_ids));

insert into public.meltdown_sites (
  meltdown_id, label, geom, qr_code, state
)
select meltdown_id, 'North', extensions.st_point(77.5946, 12.9716)::extensions.geography,
  'TO5M|ADMIN-NORTH', 'red'::public.site_state
from am_ids
union all
select meltdown_id, 'South', extensions.st_point(77.5956, 12.9726)::extensions.geography,
  'TO5M|ADMIN-SOUTH', 'red'::public.site_state
from am_ids;

-- guards -----------------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from am_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_positions(%L)', (select event_id from am_ids)),
  'P0001', 'not_admin', 'a team cannot read admin positions'
);

select throws_ok(
  format('select public.rpc_admin_meltdown(%L)', (select event_id from am_ids)),
  'P0001', 'not_admin', 'a team cannot read the meltdown QR payload'
);

select throws_ok(
  format('select public.rpc_admin_map_features(%L)', (select event_id from am_ids)),
  'P0001', 'not_admin', 'a team cannot read the full admin map'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from am_ids), 'role', 'authenticated')::text,
  true
);

-- positions --------------------------------------------------------------
create temp table pos as
select public.rpc_admin_positions((select event_id from am_ids)) as j;

select is(jsonb_array_length((select j from pos)), 1, 'the admin sees one team position');
select is((select j -> 0 ->> 'name' from pos), 'Map Team', 'the position carries the team name');
select is(round(((select j -> 0 ->> 'lat' from pos)::numeric)::numeric, 4), 12.9716,
  'the position carries the latitude');

create temp table pos_future as
select public.rpc_admin_positions(
  (select event_id from am_ids), now() + interval '1 hour'
) as j;

select is(jsonb_array_length((select j from pos_future)), 0,
  'updated_since filters old positions');

-- meltdown QR payload ----------------------------------------------------
create temp table melt as
select public.rpc_admin_meltdown((select event_id from am_ids)) as j;

select is((select j ->> 'state' from melt), 'active', 'the admin sees the active meltdown');
select is(jsonb_array_length((select j -> 'sites' from melt)), 2,
  'both meltdown sites are returned');
select is((
  select count(*)::int from jsonb_array_elements((select j -> 'sites' from melt)) site
  where site ->> 'qr_code' like 'TO5M|%'
), 2, 'both QR codes are returned to the admin');

create temp table melt_empty as
select public.rpc_admin_meltdown((select other_event from am_ids)) as j;

select ok((select j from melt_empty) is null,
  'an event without a meltdown returns null');

select is((select j ->> 'name' from melt_empty), null,
  'an event without a meltdown returns null');

-- full map overlays -------------------------------------------------------
create temp table map_features as
select public.rpc_admin_map_features((select event_id from am_ids)) as j;

select is(jsonb_array_length((select j -> 'zones' from map_features)), 1,
  'the admin map returns the zone outline');

select is(jsonb_array_length((select j -> 'tasks' from map_features)), 1,
  'the admin map returns every riddle');

select is(
  (select (elem ->> 'gate_required')::boolean
   from jsonb_array_elements((select j -> 'tasks' from map_features)) elem),
  true,
  'the task carries its gate state'
);

select is(
  (select elem ->> 'zone_label'
   from jsonb_array_elements((select j -> 'tasks' from map_features)) elem),
  'Z01',
  'the task carries its zone label'
);

select is(jsonb_array_length((select j -> 'stations' from map_features)), 1,
  'the admin map returns every station');

select is(jsonb_array_length((select j -> 'lootboxes' from map_features)), 1,
  'the admin map returns every lootbox');

select is(
  (select (elem ->> 'gate_required')::boolean
   from jsonb_array_elements((select j -> 'lootboxes' from map_features)) elem),
  true,
  'a new lootbox is gated by default'
);

select is(
  (select elem -> 'geometry' ->> 'type'
   from jsonb_array_elements((select j -> 'zones' from map_features)) elem),
  'Polygon',
  'the zone outline is GeoJSON'
);

select * from finish();
rollback;
