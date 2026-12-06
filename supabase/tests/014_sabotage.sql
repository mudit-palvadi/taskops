begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(40);

create temp table sab_ids (
  imposter_uid uuid,
  shield_uid uuid,
  normal_uid uuid,
  staff_uid uuid,
  admin_uid uuid,
  event_id uuid,
  imposter_team uuid,
  shield_team uuid,
  normal_team uuid,
  zone1 uuid,
  zone2 uuid,
  zone3 uuid,
  zone4 uuid,
  station_id uuid,
  task_id uuid,
  imposter_session uuid,
  shield_session uuid,
  normal_session uuid,
  imposter_claim uuid,
  shield_claim uuid,
  normal_claim uuid,
  sabotage_id uuid
) on commit drop;

insert into sab_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sab-imposter@taskops.test',
  extensions.crypt('Imposter-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sab-shield@taskops.test',
  extensions.crypt('Shield-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sab-normal@taskops.test',
  extensions.crypt('Normal-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sab-staff@taskops.test',
  extensions.crypt('Staff-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sab-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
);

update sab_ids
set imposter_uid = (select id from auth.users where email = 'sab-imposter@taskops.test'),
    shield_uid = (select id from auth.users where email = 'sab-shield@taskops.test'),
    normal_uid = (select id from auth.users where email = 'sab-normal@taskops.test'),
    staff_uid = (select id from auth.users where email = 'sab-staff@taskops.test'),
    admin_uid = (select id from auth.users where email = 'sab-admin@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Sabotage Test', 'live', now() - interval '21 minutes', 'UTC')
returning id;

update sab_ids
set event_id = (select id from public.events where name = 'Sabotage Test');

insert into public.game_config (event_id, key, value)
select event_id, 'imposter_unlock_minute', '20'::jsonb from sab_ids
union all
select event_id, 'zone_block_duration_s', '600'::jsonb from sab_ids
union all
select event_id, 'zone_block_max_zones', '3'::jsonb from sab_ids;

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, q, 0, 'A' || (q + 1),
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946 + q * 0.001, 12.9716)::extensions.geography
from sab_ids
cross join generate_series(0, 3) as q;

update sab_ids
set zone1 = (select id from public.zones where label = 'A1'),
    zone2 = (select id from public.zones where label = 'A2'),
    zone3 = (select id from public.zones where label = 'A3'),
    zone4 = (select id from public.zones where label = 'A4');

insert into public.stations (event_id, name, geom)
select event_id, 'Sabotage Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from sab_ids;

update sab_ids
set station_id = (select id from public.stations where name = 'Sabotage Station');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select event_id, zone1, station_id, 'Sabotage Task', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from sab_ids;

update sab_ids
set task_id = (select id from public.tasks where riddle_md = 'Sabotage Task');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Imposter Team', 'imposter team',
       'sab-imposter@teams.taskops.example', imposter_uid, '#F5A623' from sab_ids
union all
select event_id, 'Shield Team', 'shield team',
       'sab-shield@teams.taskops.example', shield_uid, '#3FA9F5' from sab_ids
union all
select event_id, 'Normal Team', 'normal team',
       'sab-normal@teams.taskops.example', normal_uid, '#50E3C2' from sab_ids;

update sab_ids
set imposter_team = (select id from public.teams where name = 'Imposter Team'),
    shield_team = (select id from public.teams where name = 'Shield Team'),
    normal_team = (select id from public.teams where name = 'Normal Team');

update public.teams
set is_imposter = true
where id = (select imposter_team from sab_ids);

update public.teams
set shield_until = now() + interval '10 minutes'
where id = (select shield_team from sab_ids);

insert into public.staff (auth_uid, role, station_id, display_name)
select staff_uid, 'volunteer'::public.staff_role, station_id, 'Sabotage Staff' from sab_ids
union all
select admin_uid, 'admin'::public.staff_role, null, 'Sabotage Admin' from sab_ids;

insert into public.riddle_sessions (event_id, team_id, task_id, state, entered_at)
select event_id, imposter_team, task_id, 'active'::public.session_state, now() from sab_ids
union all
select event_id, shield_team, task_id, 'active'::public.session_state, now() from sab_ids
union all
select event_id, normal_team, task_id, 'active'::public.session_state, now() from sab_ids;

update sab_ids
set imposter_session = (select id from public.riddle_sessions where team_id = imposter_team),
    shield_session = (select id from public.riddle_sessions where team_id = shield_team),
    normal_session = (select id from public.riddle_sessions where team_id = normal_team);

insert into public.riddle_intervals (session_id, started_at)
select imposter_session, now() - interval '10 minutes' from sab_ids
union all
select shield_session, now() - interval '10 minutes' from sab_ids
union all
select normal_session, now() - interval '10 minutes' from sab_ids;

insert into public.finish_claims (code, session_id, team_id, task_id, created_at)
select 'IMP', imposter_session, imposter_team, task_id, now() from sab_ids
union all
select 'SHIELD', shield_session, shield_team, task_id, now() from sab_ids
union all
select 'NORMAL', normal_session, normal_team, task_id, now() from sab_ids;

update sab_ids
set imposter_claim = (select id from public.finish_claims where code = 'IMP'),
    shield_claim = (select id from public.finish_claims where code = 'SHIELD'),
    normal_claim = (select id from public.finish_claims where code = 'NORMAL');

-- imposter validation ---------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select normal_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_use_imposter(%L, %L)',
    'zone_lockout', array[(select zone1 from sab_ids)]),
  'P0001', 'not_imposter', 'a normal team cannot use the imposter power'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

update public.events
set starts_at = now()
where id = (select event_id from sab_ids);

select throws_ok(
  format('select public.rpc_use_imposter(%L, %L)',
    'zone_lockout', array[(select zone1 from sab_ids)]),
  'P0001', 'imposter_locked', 'the imposter is locked before the unlock minute'
);

update public.events
set starts_at = now() - interval '21 minutes'
where id = (select event_id from sab_ids);

delete from public.game_config
where event_id = (select event_id from sab_ids) and key = 'imposter_unlock_minute';

select throws_ok(
  format('select public.rpc_use_imposter(%L, %L)',
    'zone_lockout', array[(select zone1 from sab_ids)]),
  'P0001', 'config_not_configured', 'missing sabotage config is refused'
);

insert into public.game_config (event_id, key, value)
select event_id, 'imposter_unlock_minute', '20'::jsonb from sab_ids;

select throws_ok(
  'select public.rpc_use_imposter(''zone_lockout'', ''{}''::uuid[])',
  'P0001', 'zone_required', 'a zone is required'
);

select throws_ok(
  format('select public.rpc_use_imposter(%L, %L)',
    'zone_lockout',
    array[
      (select zone1 from sab_ids),
      (select zone2 from sab_ids),
      (select zone3 from sab_ids),
      (select zone4 from sab_ids)
    ]),
  'P0001', 'too_many_zones', 'at most three zones are allowed'
);

select throws_ok(
  format('select public.rpc_use_imposter(%L, %L)',
    'zone_lockout', array[gen_random_uuid()]),
  'P0001', 'zone_not_found', 'a zone outside the event is refused'
);

create temp table use1 as
select public.rpc_use_imposter(
  'zone_lockout',
  array[(select zone1 from sab_ids), (select zone2 from sab_ids)]
) as j;

update sab_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from use1);

select isnt((select j ->> 'sabotage_id' from use1), null,
  'the imposter starts a zone block');
select is((select j ->> 'kind' from use1), 'zone_lockout',
  'the sabotage kind is returned');
select is((
  select cardinality(target_zone_ids) from public.sabotages
  where id = (select sabotage_id from sab_ids)
), 2, 'the sabotage records two target zones');
select is((
  select count(*)::int from public.zone_blackouts
  where event_id = (select event_id from sab_ids) and reason = 'sabotage'
), 1, 'the block is a zone_blackouts row');

select is((select is_imposter from public.teams where id = (select imposter_team from sab_ids)), true,
  'the imposter marker stays while the zone block is active');

create temp table use2 as
select public.rpc_use_imposter(
  'zone_lockout',
  array[(select zone1 from sab_ids), (select zone2 from sab_ids)]
) as j;

select is((select j ->> 'sabotage_id' from use2),
  (select sabotage_id::text from sab_ids), 'a retry returns the active sabotage');

create temp table snap1 as
select public.rpc_event_snapshot(0) as j;

select is((select j -> 'team' -> 'sabotage' ->> 'id' from snap1),
  (select sabotage_id::text from sab_ids), 'the snapshot exposes the active sabotage');

create temp table me1 as
select public.rpc_team_me() as j;

select is((select j -> 'sabotage' ->> 'id' from me1),
  (select sabotage_id::text from sab_ids), 'the team header exposes the active sabotage');

-- scoring guard ---------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select staff_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_redeem_claim(%L, %L, %L)',
    (select normal_claim from sab_ids), 'good', 0),
  'P0001', 'zone_blocked', 'a normal team cannot score in the block'
);

create temp table redeem_shield as
select public.rpc_redeem_claim(
  (select shield_claim from sab_ids), 'good', 0
) as j;

select isnt((select j ->> 'checkin_id' from redeem_shield), null,
  'a shielded team can score in the block');

create temp table redeem_imposter as
select public.rpc_redeem_claim(
  (select imposter_claim from sab_ids), 'good', 0
) as j;

select isnt((select j ->> 'checkin_id' from redeem_imposter), null,
  'the imposter can score in the block');

update public.zone_blackouts
set starts_at = now() - interval '2 seconds',
    ends_at = now() - interval '1 second'
where event_id = (select event_id from sab_ids) and reason = 'sabotage';

create temp table redeem_normal as
select public.rpc_redeem_claim(
  (select normal_claim from sab_ids), 'good', 0
) as j;

select isnt((select j ->> 'checkin_id' from redeem_normal), null,
  'the normal team can score after the block ends');

select is((
  select count(*)::int from public.checkins
  where task_id = (select task_id from sab_ids)
), 3, 'all three teams have a check-in');

-- admin inject and cancel -----------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_inject_sabotage(%L, %L, %L, %L)',
    (select imposter_team from sab_ids), 'zone_lockout',
    array[(select zone3 from sab_ids)], 'busy'),
  'P0001', 'sabotage_active', 'the admin cannot inject over an active sabotage'
);

create temp table cancel1 as
select public.rpc_admin_cancel_sabotage(
  (select sabotage_id from sab_ids), 'test cancel'
) as j;

select is((select j ->> 'state' from cancel1), 'cancelled',
  'the admin cancels the active sabotage');
select is((
  select ends_at <= now() from public.zone_blackouts
  where event_id = (select event_id from sab_ids) and reason = 'sabotage'
), true, 'the cancel ends the blackout');
select is((select is_imposter from public.teams where id = (select imposter_team from sab_ids)), false,
  'the admin cancel clears the imposter marker');

select public.rpc_admin_grant_imposter(
  (select imposter_team from sab_ids), 're-grant after cancel'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

create temp table snap2 as
select public.rpc_event_snapshot(0) as j;

select is((select j -> 'team' -> 'sabotage' from snap2), 'null'::jsonb,
  'the snapshot clears the cancelled sabotage');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

create temp table inject1 as
select public.rpc_admin_inject_sabotage(
  (select imposter_team from sab_ids), 'zone_lockout',
  array[(select zone3 from sab_ids), (select zone4 from sab_ids)], 'test inject'
) as j;

update sab_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from inject1);

select isnt((select j ->> 'sabotage_id' from inject1), null,
  'the admin injects a zone block');
select is((
  select count(*)::int from public.zone_blackouts
  where event_id = (select event_id from sab_ids) and reason = 'sabotage'
    and ends_at > now()
), 1, 'the injected block is active');

create temp table cancel2 as
select public.rpc_admin_cancel_sabotage(
  (select sabotage_id from sab_ids), 'test cancel 2'
) as j;

select is((select j ->> 'state' from cancel2), 'cancelled',
  'the admin cancels the injected block');
select is((select is_imposter from public.teams where id = (select imposter_team from sab_ids)), false,
  'the second admin cancel also clears the imposter marker');

select public.rpc_admin_grant_imposter(
  (select imposter_team from sab_ids), 're-grant for expiry'
);

select throws_ok(
  format('select public.rpc_admin_cancel_sabotage(%L, %L)',
    (select sabotage_id from sab_ids), 'again'),
  'P0001', 'sabotage_not_active', 'a second cancel is refused'
);

select throws_ok(
  format('select public.rpc_admin_inject_sabotage(%L, %L, %L, %L)',
    (select normal_team from sab_ids), 'zone_lockout',
    array[(select zone1 from sab_ids)], 'normal'),
  'P0001', 'not_imposter', 'the admin cannot inject for a normal team'
);

select throws_ok(
  format('select public.rpc_admin_inject_sabotage(%L, %L, %L, %L)',
    (select imposter_team from sab_ids), 'zone_lockout',
    array[
      (select zone1 from sab_ids),
      (select zone2 from sab_ids),
      (select zone3 from sab_ids),
      (select zone4 from sab_ids)
    ], 'too many'),
  'P0001', 'too_many_zones', 'the admin inject respects the zone maximum'
);

select throws_ok(
  format('select public.rpc_admin_cancel_sabotage(%L, %L)',
    (select sabotage_id from sab_ids), ''),
  'P0001', 'reason_required', 'the admin cancel needs a reason'
);

select is((
  select count(*)::int from public.audit_log
  where action = 'admin.inject_sabotage'
), 1, 'the admin inject is audited');

select is((
  select count(*)::int from public.audit_log
  where action = 'admin.cancel_sabotage'
), 2, 'the admin cancels are audited');

select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from sab_ids)
    and payload ->> 'kind' = 'sabotage.started'
), 4, 'each start broadcasts to the public and team topics');

select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from sab_ids)
    and payload ->> 'kind' = 'sabotage.resolved'
), 4, 'each cancel broadcasts to the public and team topics');

-- natural zone-block expiry clears the imposter marker -------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from sab_ids), 'role', 'authenticated')::text,
  true
);

create temp table use3 as
select public.rpc_use_imposter(
  'zone_lockout', array[(select zone3 from sab_ids)]
) as j;

update sab_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from use3);

update public.sabotages
set started_at = now() - interval '2 seconds',
    ends_at = now() - interval '1 second'
where id = (select sabotage_id from sab_ids);

update public.zone_blackouts
set starts_at = now() - interval '2 seconds',
    ends_at = now() - interval '1 second'
where event_id = (select event_id from sab_ids) and reason = 'sabotage';

create temp table expiry_tick as
select public.tick_meltdowns() as changed;

select is((select is_imposter from public.teams where id = (select imposter_team from sab_ids)), false,
  'the expiry clears the imposter marker');
select is((select state from public.sabotages where id = (select sabotage_id from sab_ids)), 'resolved',
  'the expired zone block is resolved');
select is((select changed from expiry_tick), 1,
  'the tick reports the zone-block expiry');

create temp table snap3 as
select public.rpc_event_snapshot(0) as j;

select is((select j -> 'team' ->> 'is_imposter' from snap3), 'false',
  'the snapshot no longer marks the team as the imposter');

select * from finish();
rollback;
