begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(8);

create temp table rot_ids (
  team_uid uuid,
  event_id uuid,
  team_id uuid,
  station_id uuid,
  zone1 uuid,
  zone2 uuid,
  zone3 uuid,
  task1 uuid,
  session_id uuid,
  blackout_id uuid
) on commit drop;

insert into rot_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'rotation-team@taskops.test',
  extensions.crypt('Rotation-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update rot_ids
set team_uid = (select id from auth.users where email = 'rotation-team@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Rotation Test', 'live', now() - interval '21 minutes', 'UTC');

update rot_ids
set event_id = (select id from public.events where name = 'Rotation Test');

insert into public.game_config (event_id, key, value)
select event_id, 'rotation_interval_s', '1200'::jsonb from rot_ids
union all
select event_id, 'rotation_duration_s', '180'::jsonb from rot_ids
union all
select event_id, 'rotation_zone_count', '5'::jsonb from rot_ids;

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Rotation Team', 'rotation team',
       'rotation-team@teams.taskops.example', team_uid, '#3FA9F5'
from rot_ids;

update rot_ids
set team_id = (select id from public.teams where name = 'Rotation Team');

insert into public.stations (event_id, name, geom)
select event_id, 'Rotation Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from rot_ids;

update rot_ids set station_id = (select id from public.stations where name = 'Rotation Station');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'R1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705,77.5962 12.9705,77.5962 12.9727,77.5930 12.9727,77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from rot_ids
union all
select event_id, 1, 0, 'R2',
  extensions.st_geomfromtext(
    'POLYGON((77.5963 12.9705,77.5995 12.9705,77.5995 12.9727,77.5963 12.9727,77.5963 12.9705))',
    4326
  ),
  extensions.st_point(77.5979, 12.9716)::extensions.geography
from rot_ids
union all
select event_id, 2, 0, 'R3',
  extensions.st_geomfromtext(
    'POLYGON((77.5996 12.9705,77.6028 12.9705,77.6028 12.9727,77.5996 12.9727,77.5996 12.9705))',
    4326
  ),
  extensions.st_point(77.6012, 12.9716)::extensions.geography
from rot_ids
union all
select event_id, 3, 0, 'R4',
  extensions.st_geomfromtext(
    'POLYGON((77.6029 12.9705,77.6061 12.9705,77.6061 12.9727,77.6029 12.9727,77.6029 12.9705))',
    4326
  ),
  extensions.st_point(77.6045, 12.9716)::extensions.geography
from rot_ids
union all
select event_id, 4, 0, 'R5',
  extensions.st_geomfromtext(
    'POLYGON((77.6062 12.9705,77.6094 12.9705,77.6094 12.9727,77.6062 12.9727,77.6062 12.9705))',
    4326
  ),
  extensions.st_point(77.6078, 12.9716)::extensions.geography
from rot_ids;

update rot_ids
set zone1 = (select id from public.zones where label = 'R1'),
    zone2 = (select id from public.zones where label = 'R2'),
    zone3 = (select id from public.zones where label = 'R3');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id, zone1, station_id, 'Rotation Task One', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from rot_ids
union all
select event_id, zone2, station_id, 'Rotation Task Two', 100,
       extensions.st_point(77.5979, 12.9716)::extensions.geography, 50
from rot_ids;

update rot_ids
set task1 = (select id from public.tasks where riddle_md = 'Rotation Task One');

insert into public.riddle_sessions (event_id, team_id, task_id, state)
select event_id, team_id, task1, 'active' from rot_ids;

update rot_ids
set session_id = (select id from public.riddle_sessions
                  where team_id = (select team_id from rot_ids) limit 1);

create temp table rot_tick as
select public.tick_rotations() as changed;

select is((select changed from rot_tick), 1, 'the rotation creates one block');

select is((
  select cardinality(zone_ids) between 4 and 5 from public.zone_blackouts
  where reason = 'rotation'
), true, 'the rotation blocks four or five zones');

update public.zone_blackouts
set zone_ids = array[(select zone1 from rot_ids)]
where reason = 'rotation' and rotation_index = 1;

select is((
  select starts_at = (select starts_at + interval '20 minutes'
                      from public.events where id = (select event_id from rot_ids))
  from public.zone_blackouts where reason = 'rotation'
), true, 'the block starts on the 20-minute slot');

select is((
  select ends_at = (select starts_at + interval '23 minutes'
                    from public.events where id = (select event_id from rot_ids))
  from public.zone_blackouts where reason = 'rotation'
), true, 'the demo duration is three minutes');

create temp table rot_tick2 as
select public.tick_rotations() as changed;

select is((select changed from rot_tick2), 0, 'a repeated tick does not duplicate the block');

select is((
  select count(*)::int from public.broadcast_outbox
  where payload ->> 'kind' = 'blackout.changed'
    and payload ->> 'reason' = 'rotation'
), 1, 'the rotation broadcasts once');

select throws_ok(
  format(
    'insert into public.checkins (event_id, team_id, task_id, station_id, session_id, elapsed_seconds, base_awarded, time_mult) values (%L, %L, %L, %L, %L, 10, 100, 1)',
    (select event_id from rot_ids),
    (select team_id from rot_ids),
    (select task1 from rot_ids),
    (select station_id from rot_ids),
    (select session_id from rot_ids)
  ),
  'P0001', 'zone_blocked', 'an award inside a rotation block is refused'
);

create temp table rot_reveal as
with ins as (
  insert into public.task_reveals (team_id, task_id)
  values ((select team_id from rot_ids), (select task1 from rot_ids))
  returning task_id
)
select count(*)::int as n from ins;

select is((select n from rot_reveal), 0,
  'a new task reveal is skipped during the block');

select * from finish();
rollback;
