begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(66);

create temp table admin_ids (
  admin_uid uuid,
  admin2_uid uuid,
  volunteer_uid uuid,
  team_uid uuid,
  imposter_uid uuid,
  event_id uuid,
  event2_id uuid,
  station_a uuid,
  station_b uuid,
  station_other uuid,
  zone1 uuid,
  zone2 uuid,
  task_id uuid,
  team_id uuid,
  imposter_team_id uuid,
  session_id uuid,
  sabotage_id uuid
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
  'admin-console-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-console-admin2@taskops.test',
  extensions.crypt('Admin2-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-console-vol@taskops.test',
  extensions.crypt('Vol-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-console-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-console-imposter@taskops.test',
  extensions.crypt('Imposter-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update admin_ids
set admin_uid = (
      select id from auth.users where email = 'admin-console-admin@taskops.test'
    ),
    admin2_uid = (
      select id from auth.users
      where email = 'admin-console-admin2@taskops.test'
    ),
    volunteer_uid = (
      select id from auth.users where email = 'admin-console-vol@taskops.test'
    ),
    team_uid = (
      select id from auth.users where email = 'admin-console-team@taskops.test'
    ),
    imposter_uid = (
      select id from auth.users
      where email = 'admin-console-imposter@taskops.test'
    );

insert into public.events (name, phase, starts_at, timezone)
values ('Admin Console Test', 'live', now() - interval '1 hour', 'UTC')
returning id;

update admin_ids
set event_id = (select id from public.events where name = 'Admin Console Test');

insert into public.events (name, phase, timezone)
values ('Admin Console Other', 'lobby', 'UTC')
returning id;

update admin_ids
set event2_id = (select id from public.events where name = 'Admin Console Other');

insert into public.game_config (event_id, key, value)
select event_id, 'staff_passcode_interval_s', '300'::jsonb from admin_ids
union all
select event_id, 'staff_passcode_digits', '6'::jsonb from admin_ids
union all
select event_id, 'staff_passcode_grace_s', '30'::jsonb from admin_ids
union all
select event_id, 'staff_passcode_attempts_per_minute', '10'::jsonb
  from admin_ids
union all
select event_id, 'imposter_unlock_minute', '0'::jsonb from admin_ids
union all
select event_id, 'zone_block_duration_s', '600'::jsonb from admin_ids
union all
select event_id, 'zone_block_max_zones', '3'::jsonb from admin_ids;

insert into public.stations (event_id, name, geom)
select event_id, 'Station A',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from admin_ids
union all
select event_id, 'Station B',
       extensions.st_point(77.5956, 12.9726)::extensions.geography
from admin_ids
union all
select event2_id, 'Other Station',
       extensions.st_point(77.6000, 12.9800)::extensions.geography
from admin_ids;

update admin_ids
set station_a = (select id from public.stations where name = 'Station A'),
    station_b = (select id from public.stations where name = 'Station B'),
    station_other = (select id from public.stations where name = 'Other Station');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'Z01',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from admin_ids
union all
select event_id, 1, 0, 'Z02',
  extensions.st_geomfromtext(
    'POLYGON((77.5962 12.9705, 77.5994 12.9705, 77.5994 12.9727, 77.5962 12.9727, 77.5962 12.9705))',
    4326
  ),
  extensions.st_point(77.5978, 12.9716)::extensions.geography
from admin_ids;

update admin_ids
set zone1 = (
      select id from public.zones
      where label = 'Z01' and event_id = (select event_id from admin_ids)
    ),
    zone2 = (
      select id from public.zones
      where label = 'Z02' and event_id = (select event_id from admin_ids)
    );

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id, zone1, station_a, 'Admin Task', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from admin_ids;

update admin_ids
set task_id = (select id from public.tasks where riddle_md = 'Admin Task');

insert into public.teams (
  event_id, name, login_name, login_email, auth_uid, color
)
select event_id, 'Admin Team', 'admin team',
       'admin-console-team@teams.taskops.example', team_uid, '#3FA9F5'
from admin_ids
union all
select event_id, 'Imposter Team', 'admin imposter team',
       'admin-console-imposter@teams.taskops.example', imposter_uid, '#F5A623'
from admin_ids;

update admin_ids
set team_id = (select id from public.teams where name = 'Admin Team'),
    imposter_team_id = (select id from public.teams where name = 'Imposter Team');

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null::uuid, 'Console Admin' from admin_ids
union all
select admin2_uid, 'admin'::public.staff_role, null::uuid, 'Second Admin' from admin_ids
union all
select volunteer_uid, 'volunteer'::public.staff_role, station_a, 'Console Volunteer'
  from admin_ids;

-- Keep the last-admin guard deterministic even when the demo seed is loaded.
update public.staff s
set active = false
where s.role = 'admin'
  and s.auth_uid <> (select admin_uid from admin_ids)
  and s.auth_uid <> (select admin2_uid from admin_ids);

insert into public.riddle_sessions (event_id, team_id, task_id, state, entered_at)
select event_id, team_id, task_id, 'active'::public.session_state, now()
from admin_ids;

update admin_ids
set session_id = (
  select rs.id
  from public.riddle_sessions rs
  where rs.team_id = admin_ids.team_id
);

insert into public.riddle_intervals (session_id, started_at)
select session_id, now() - interval '2 minutes' from admin_ids;

-- permissions ------------------------------------------------------------
select is(
  has_function_privilege(
    'authenticated', 'public.rpc_admin_stations(uuid)', 'EXECUTE'
  ),
  true,
  'authenticated can execute the station list'
);

select is(
  has_function_privilege(
    'anon', 'public.rpc_admin_staff(uuid)', 'EXECUTE'
  ),
  false,
  'anon cannot execute the staff list'
);

select is(
  has_function_privilege(
    'anon',
    'public.rpc_admin_create_station(uuid,text,double precision,double precision)',
    'EXECUTE'
  ),
  false,
  'anon cannot create stations'
);

select is(
  has_function_privilege(
    'anon', 'public.rpc_admin_assign_station(uuid,uuid)', 'EXECUTE'
  ),
  false,
  'anon cannot assign stations'
);

select is(
  has_function_privilege('anon', 'public.rpc_admin_zones(uuid)', 'EXECUTE'),
  false,
  'anon cannot read zones'
);

select is(
  has_function_privilege('anon', 'public.rpc_admin_sabotages(uuid)', 'EXECUTE'),
  false,
  'anon cannot read sabotages'
);

-- authorization ----------------------------------------------------------
select set_config('request.jwt.claims', '{}', true);

select throws_ok(
  format('select public.rpc_admin_stations(%L)', (select event_id from admin_ids)),
  'P0001', 'not_authenticated', 'an anonymous caller cannot list stations'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_staff(%L)', (select event_id from admin_ids)),
  'P0001', 'not_admin', 'a team account cannot list staff'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select volunteer_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select throws_ok(
  format(
    'select public.rpc_admin_create_station(%L, %L, %L, %L)',
    (select event_id from admin_ids), 'Volunteer Station', 12.97, 77.59
  ),
  'P0001', 'not_admin', 'a volunteer cannot create a station'
);

-- station reads and validation ------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select admin_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (select jsonb_array_length(public.rpc_admin_stations(event_id)) from admin_ids),
  2,
  'the station list only returns the event stations'
);

select is(
  (
    select station ->> 'zone_label'
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_stations(event_id)) station
    where station ->> 'name' = 'Station A'
  ),
  'Z01',
  'a station includes its task zone'
);

select is(
  (
    select (station ->> 'volunteer_count')::integer
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_stations(event_id)) station
    where station ->> 'name' = 'Station A'
  ),
  1,
  'a station includes its active volunteer count'
);

select throws_ok(
  format(
    'select public.rpc_admin_create_station(%L, %L, %L, %L)',
    (select event_id from admin_ids), '   ', 12.9716, 77.5946
  ),
  'P0001', 'invalid_name', 'a blank station name is refused'
);

select throws_ok(
  format(
    'select public.rpc_admin_create_station(%L, %L, %L, %L)',
    (select event_id from admin_ids), 'Bad Latitude', 91, 77.5946
  ),
  'P0001', 'invalid_latitude', 'an out-of-range latitude is refused'
);

select throws_ok(
  format(
    'select public.rpc_admin_create_station(%L, %L, %L, %L)',
    (select event_id from admin_ids), 'Station A', 12.9716, 77.5946
  ),
  'P0001', 'station_exists', 'a duplicate station name is refused'
);

create temp table created_station as
select public.rpc_admin_create_station(
  (select event_id from admin_ids), 'Station C', 12.9736, 77.5966
) as j;

select isnt(
  (select j ->> 'id' from created_station),
  null,
  'an admin creates a station'
);

select is(
  (select count(*)::integer from public.stations
   where event_id = (select event_id from admin_ids)),
  3,
  'the created station is stored'
);

select is(
  (
    select public.rpc_admin_update_station(
      (select (j ->> 'id')::uuid from created_station),
      'Station C2', 12.9737, 77.5967
    ) ->> 'name'
  ),
  'Station C2',
  'an admin updates a station'
);

select throws_ok(
  format(
    'select public.rpc_admin_update_station(%L, %L, %L, %L)',
    (select (j ->> 'id')::uuid from created_station),
    'Station B', 12.9737, 77.5967
  ),
  'P0001', 'station_exists', 'updating onto a duplicate name is refused'
);

select throws_ok(
  format(
    'select public.rpc_admin_update_station(%L, %L, %L, %L)',
    gen_random_uuid(), 'Missing', 12.9737, 77.5967
  ),
  'P0001', 'station_not_found', 'updating a missing station is refused'
);

-- staff list and assignment ---------------------------------------------
select is(
  (
    select count(*)::integer
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_staff(event_id)) staff
    where staff ->> 'display_name' in (
      'Console Admin', 'Second Admin', 'Console Volunteer'
    )
  ),
  3,
  'the staff list includes admins and event volunteers'
);

select is(
  (
    select staff ->> 'email'
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_staff(event_id)) staff
    where staff ->> 'display_name' = 'Console Volunteer'
  ),
  'admin-console-vol@taskops.test',
  'the staff list joins the auth email'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select volunteer_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

create temp table passcode_before as
select public.rpc_staff_passcode() as j;

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select admin_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (
    select public.rpc_admin_assign_station(
      (select id from public.staff where display_name = 'Console Volunteer'),
      (select station_b from admin_ids)
    ) ->> 'station_id'
  ),
  (select station_b::text from admin_ids),
  'an admin moves a volunteer to another station'
);

select is(
  (
    select count(*)::integer
    from public.staff_passcodes
    where staff_id = (
      select id from public.staff where display_name = 'Console Volunteer'
    )
  ),
  0,
  'moving a volunteer clears their old passcodes'
);

select is(
  (
    select payload ->> 'kind'
    from public.broadcast_outbox
    where event_id = (select event_id from admin_ids)
      and topic = 'ev:' || (select event_id from admin_ids)::text || ':staff'
    order by id desc
    limit 1
  ),
  'staff.updated',
  'the staff topic is told about the move'
);

select is(
  (
    select count(*)::integer
    from public.audit_log
    where action = 'admin.assign_station'
      and payload ->> 'staff_id' = (
        select id::text from public.staff where display_name = 'Console Volunteer'
      )
  ),
  1,
  'the station move is audited'
);

select throws_ok(
  format(
    'select public.rpc_admin_assign_station(%L, %L)',
    (select id from public.staff where role = 'admin' limit 1),
    (select station_a from admin_ids)
  ),
  'P0001', 'staff_not_volunteer', 'an admin cannot be assigned to a station'
);

select throws_ok(
  format(
    'select public.rpc_admin_assign_station(%L, %L)',
    (select id from public.staff where display_name = 'Console Volunteer'),
    (select station_other from admin_ids)
  ),
  'P0001', 'station_event_mismatch', 'a volunteer cannot move across events'
);

select throws_ok(
  format(
    'insert into public.staff (auth_uid, role, display_name) values (%L, %L, %L)',
    (select team_uid from admin_ids), 'volunteer', 'No Station'
  ),
  'P0001', 'staff_station_missing', 'a volunteer cannot be stored without a station'
);

-- deactivation blocks login, passcode, and unlock ------------------------
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select volunteer_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

create temp table passcode_after_move as
select public.rpc_staff_passcode() as j;

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select admin_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (
    select public.rpc_admin_set_staff_active(
      (select id from public.staff where display_name = 'Console Volunteer'),
      false
    ) ->> 'active'
  ),
  'false',
  'an admin deactivates a volunteer'
);

select is(
  (
    select count(*)::integer
    from public.staff_passcodes
    where staff_id = (
      select id from public.staff where display_name = 'Console Volunteer'
    )
  ),
  0,
  'deactivation clears the volunteer passcodes'
);

select is(
  (
    select payload ->> 'active'
    from public.broadcast_outbox
    where event_id = (select event_id from admin_ids)
      and topic = 'ev:' || (select event_id from admin_ids)::text || ':staff'
      and payload ->> 'staff_id' = (
        select id::text from public.staff where display_name = 'Console Volunteer'
      )
    order by id desc
    limit 1
  ),
  'false',
  'the staff topic is told about the deactivation'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select volunteer_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select throws_ok(
  'select public.rpc_staff_me()',
  'P0001', 'not_staff', 'a deactivated volunteer cannot load a profile'
);

select throws_ok(
  'select public.rpc_staff_passcode()',
  'P0001', 'not_staff', 'a deactivated volunteer cannot read a passcode'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (
    select public.rpc_unlock_riddle(
      (select session_id from admin_ids),
      (select j ->> 'code' from passcode_after_move)
    ) ->> 'error'
  ),
  'invalid_passcode',
  'a deactivated volunteer code cannot unlock a riddle'
);

-- last-admin guard -------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select admin_uid from admin_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (
    select public.rpc_admin_set_staff_active(
      (select id from public.staff where display_name = 'Second Admin'),
      false
    ) ->> 'changed'
  ),
  'true',
  'one of two active admins can be deactivated'
);

select is(
  (
    select count(*)::integer
    from public.staff
    where role = 'admin'
      and active
      and auth_uid in (
        (select admin_uid from admin_ids),
        (select admin2_uid from admin_ids)
      )
  ),
  1,
  'one active admin remains'
);

select throws_ok(
  format(
    'select public.rpc_admin_set_staff_active(%L, false)',
    (select id from public.staff where display_name = 'Console Admin')
  ),
  'P0001', 'last_admin', 'the last active admin cannot be deactivated'
);

-- zones and sabotage -----------------------------------------------------
select is(
  (select jsonb_array_length(public.rpc_admin_zones(event_id)) from admin_ids),
  2,
  'the zone list returns the event zones'
);

select is(
  (select zone ->> 'label'
   from admin_ids, jsonb_array_elements(public.rpc_admin_zones(event_id)) zone
   limit 1),
  'Z01',
  'zones are ordered by label'
);

select is(
  (
    select (zone ->> 'q')::integer
    from admin_ids, jsonb_array_elements(public.rpc_admin_zones(event_id)) zone
    where zone ->> 'label' = 'Z02'
  ),
  1,
  'a zone carries its q/r coordinates'
);

select is(
  (
    select public.rpc_admin_grant_imposter(
      (select imposter_team_id from admin_ids), 'admin console test'
    ) ->> 'is_imposter'
  ),
  'true',
  'the admin grants the imposter power'
);

create temp table revoked as
select public.rpc_admin_revoke_imposter(
  (select imposter_team_id from admin_ids), 'mis-granted'
) as j;

select is(
  (select j ->> 'changed' from revoked),
  'true',
  'the admin removes the imposter power'
);

select is(
  (select is_imposter from public.teams
   where id = (select imposter_team_id from admin_ids)),
  false,
  'the removed team is no longer an imposter'
);

create temp table revoked_again as
select public.rpc_admin_revoke_imposter(
  (select imposter_team_id from admin_ids), 'already removed'
) as j;

select is(
  (select j ->> 'changed' from revoked_again),
  'false',
  'removing the power twice is a no-op'
);

create temp table regranted as
select public.rpc_admin_grant_imposter(
  (select imposter_team_id from admin_ids), 'admin console test'
) as j;

select is(
  (select j ->> 'is_imposter' from regranted),
  'true',
  'the admin can grant the power again'
);

create temp table injected as
select public.rpc_admin_inject_sabotage(
  (select imposter_team_id from admin_ids),
  'zone_lockout',
  array[(select zone1 from admin_ids)],
  'admin console inject'
) as j;

update admin_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from injected);

insert into public.sabotages (
  event_id, kind, imposter_team_id, target_zone_ids, state,
  started_at, ends_at, resolved_at
)
select event_id, 'zone_lockout', team_id, array[zone2], 'cancelled',
       now() + interval '5 minutes', now() + interval '10 minutes', now()
from admin_ids;

select is(
  (select jsonb_array_length(public.rpc_admin_sabotages(event_id)) from admin_ids),
  2,
  'the sabotage list returns recent rows'
);

select is(
  (
    select sabotage ->> 'id'
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_sabotages(event_id)) sabotage
    limit 1
  ),
  (select sabotage_id::text from admin_ids),
  'the active sabotage is listed first'
);

select is(
  (
    select sabotage ->> 'team_name'
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_sabotages(event_id)) sabotage
    where sabotage ->> 'id' = (select sabotage_id::text from admin_ids)
  ),
  'Imposter Team',
  'a sabotage carries its team name'
);

select is(
  (
    select (sabotage -> 'meltdown_id')
    from admin_ids,
      jsonb_array_elements(public.rpc_admin_sabotages(event_id)) sabotage
    where sabotage ->> 'id' = (select sabotage_id::text from admin_ids)
  ),
  'null'::jsonb,
  'a zone block has no meltdown'
);

select throws_ok(
  format('select public.rpc_admin_revoke_imposter(%L, %L)',
    (select imposter_team_id from admin_ids), 'active sabotage'),
  'P0001', 'sabotage_active',
  'an active sabotage blocks removing the power'
);

select public.rpc_admin_cancel_sabotage(
  (select sabotage_id from admin_ids), 'clear before revoke'
);

select is(
  (select is_imposter from public.teams
   where id = (select imposter_team_id from admin_ids)),
  false,
  'the cancel clears the imposter marker'
);

create temp table revoked_after_cancel as
select public.rpc_admin_revoke_imposter(
  (select imposter_team_id from admin_ids), 'after cancel'
) as j;

select is(
  (select j ->> 'changed' from revoked_after_cancel),
  'false',
  'revoking after a cancel is a no-op'
);

select is(
  (select count(*)::integer from public.audit_log
   where action = 'admin.revoke_imposter'),
  1,
  'imposter removals are audited'
);

-- admin energy correction -------------------------------------------------
create temp table energy1 as
select public.rpc_admin_correct_energy(
  (select team_id from admin_ids), 10, 'energy test'
) as j;

select is(
  (select j ->> 'team_energy' from energy1),
  '10',
  'the admin adds energy'
);

select is(
  (select energy_cached from public.teams
   where id = (select team_id from admin_ids)),
  10,
  'the cached energy is updated'
);

select is(
  (select count(*)::integer from public.energy_ledger
   where team_id = (select team_id from admin_ids)
     and reason = 'admin_correction'),
  1,
  'the energy correction is ledgered'
);

create temp table energy2 as
select public.rpc_admin_correct_energy(
  (select team_id from admin_ids), -4, 'energy spend test'
) as j;

select is(
  (select j ->> 'team_energy' from energy2),
  '6',
  'the admin subtracts energy'
);

select throws_ok(
  format('select public.rpc_admin_correct_energy(%L, %L, %L)',
    (select team_id from admin_ids), 0, 'zero'),
  'P0001', 'invalid_delta', 'a zero energy delta is refused'
);

select throws_ok(
  format('select public.rpc_admin_correct_energy(%L, %L, %L)',
    (select team_id from admin_ids), 5, ''),
  'P0001', 'reason_required', 'an energy correction needs a reason'
);

select throws_ok(
  format('select public.rpc_admin_correct_energy(%L, %L, %L)',
    (select team_id from admin_ids), -100, 'too much'),
  'P0001', 'energy_below_zero', 'energy cannot go below zero'
);

select is(
  (select count(*)::integer from public.audit_log
   where action = 'admin.correct_energy'),
  2,
  'energy corrections are audited'
);

-- every new mutation audits ---------------------------------------------
select is(
  (select count(*)::integer from public.audit_log
   where action = 'admin.create_station'),
  1,
  'station creation is audited'
);

select is(
  (select count(*)::integer from public.audit_log
   where action = 'admin.update_station'),
  1,
  'station update is audited'
);

select is(
  (select count(*)::integer from public.audit_log
   where action = 'admin.assign_station'),
  1,
  'station assignment is audited'
);

select is(
  (select count(*)::integer from public.audit_log
   where action = 'admin.set_staff_active'),
  2,
  'deactivations are audited'
);

select * from finish();
rollback;
