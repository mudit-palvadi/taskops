begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(26);

create temp table rt_ids (
  admin_uid uuid,
  team_a_uid uuid,
  team_b_uid uuid,
  volunteer_uid uuid,
  event_id uuid,
  team_a uuid,
  team_b uuid,
  zone_id uuid,
  station_id uuid,
  task_id uuid,
  session_a uuid,
  session_b uuid,
  lootbox_id uuid,
  volunteer_staff uuid
) on commit drop;

insert into rt_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'rt-a@taskops.test',
  extensions.crypt('TeamA-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'rt-b@taskops.test',
  extensions.crypt('TeamB-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'rt-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'rt-vol@taskops.test',
  extensions.crypt('Vol-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
);

update rt_ids
set admin_uid = (select id from auth.users where email = 'rt-admin@taskops.test'),
    team_a_uid = (select id from auth.users where email = 'rt-a@taskops.test'),
    team_b_uid = (select id from auth.users where email = 'rt-b@taskops.test'),
    volunteer_uid = (select id from auth.users where email = 'rt-vol@taskops.test');

insert into public.events (name, phase, starts_at, ends_at, timezone)
values ('Team Reset Test', 'live', now() - interval '1 hour', now() + interval '1 hour', 'UTC');

update rt_ids set event_id = (select id from public.events where name = 'Team Reset Test');

select public.generate_zone_grid(event_id, 12.9716, 77.5946, 120, 3) from rt_ids;

update rt_ids
set zone_id = (
  select id from public.zones
  where event_id = (select event_id from rt_ids)
  order by q, r limit 1
);

insert into public.stations (event_id, name, geom)
select rt_ids.event_id, 'RT Station', z.center
from rt_ids join public.zones z on z.id = rt_ids.zone_id;

update rt_ids
set station_id = (
  select id from public.stations
  where event_id = (select event_id from rt_ids) and name = 'RT Station'
);

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select rt_ids.event_id, rt_ids.zone_id, rt_ids.station_id, 'RT riddle', 100,
  z.center, 40
from rt_ids join public.zones z on z.id = rt_ids.zone_id;

update rt_ids set task_id = (select id from public.tasks where event_id = (select event_id from rt_ids));

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null, 'RT Admin' from rt_ids
union all
select volunteer_uid, 'volunteer'::public.staff_role, station_id, 'Exit Volunteer'
from rt_ids;

update rt_ids
set volunteer_staff = (
  select id from public.staff where display_name = 'Exit Volunteer'
);

insert into public.teams (
  event_id, name, login_name, login_email, auth_uid, color,
  points_cached, energy_cached, is_imposter
)
select event_id, 'Team A', 'team-a', 'rt-a@teams.taskops.example', team_a_uid,
  '#3FA9F5', 50, 10, true
from rt_ids
union all
select event_id, 'Team B', 'team-b', 'rt-b@teams.taskops.example', team_b_uid,
  '#F5A623', 60, 20, false
from rt_ids;

update rt_ids
set team_a = (select id from public.teams where name = 'Team A'),
    team_b = (select id from public.teams where name = 'Team B');

insert into public.riddle_sessions (event_id, team_id, task_id, state, entered_at, finished_at)
select event_id, team_a, task_id, 'finished'::public.session_state,
  now() - interval '20 minutes', now() - interval '10 minutes'
from rt_ids
union all
select event_id, team_b, task_id, 'finished'::public.session_state,
  now() - interval '20 minutes', now() - interval '10 minutes'
from rt_ids;

update rt_ids
set session_a = (select id from public.riddle_sessions where team_id = (select team_a from rt_ids)),
    session_b = (select id from public.riddle_sessions where team_id = (select team_b from rt_ids));

insert into public.checkins (
  event_id, team_id, task_id, station_id, session_id,
  elapsed_seconds, quality, base_awarded, time_mult, rush_mult, energy_awarded
)
select event_id, team_a, task_id, station_id, session_a,
  60, 'good', 100, 1, 1, 50
from rt_ids
union all
select event_id, team_b, task_id, station_id, session_b,
  60, 'good', 100, 1, 1, 50
from rt_ids;

insert into public.finish_claims (code, session_id, team_id, task_id)
select 'TO5|RTA', session_a, team_a, task_id from rt_ids
union all
select 'TO5|RTB', session_b, team_b, task_id from rt_ids;

insert into public.lootboxes (event_id, zone_id, geom, tier, status, drop_table)
select rt_ids.event_id, rt_ids.zone_id, z.center, 'common', 'looted', '{}'::jsonb
from rt_ids join public.zones z on z.id = rt_ids.zone_id;

update rt_ids set lootbox_id = (select id from public.lootboxes where event_id = (select event_id from rt_ids));

insert into public.lootbox_claims (lootbox_id, team_id, reward_kind, reward_amount)
select lootbox_id, team_a, 'points', 25 from rt_ids;

insert into public.lootbox_gate_passes (lootbox_id, team_id)
select lootbox_id, team_a from rt_ids;

insert into public.positions (team_id, geom, accuracy_m, source, updated_at)
select team_a, z.center, 5, 'test', now() from rt_ids join public.zones z on z.id = zone_id
union all
select team_b, z.center, 5, 'test', now() from rt_ids join public.zones z on z.id = zone_id;

insert into public.zone_visits (team_id, zone_id, first_visited_at)
select team_a, zone_id, now() - interval '15 minutes' from rt_ids
union all
select team_b, zone_id, now() - interval '15 minutes' from rt_ids;

insert into public.task_reveals (team_id, task_id)
select team_a, task_id from rt_ids
union all
select team_b, task_id from rt_ids;

insert into public.score_ledger (team_id, delta, reason)
select team_a, 50, 'rt_test' from rt_ids
union all
select team_b, 60, 'rt_test' from rt_ids;

insert into public.energy_ledger (team_id, delta, reason)
select team_a, 10, 'rt_test' from rt_ids
union all
select team_b, 20, 'rt_test' from rt_ids;

insert into public.team_items (team_id, item_code, qty)
select team_a, 'hint', 1 from rt_ids
union all
select team_b, 'hint', 1 from rt_ids;

insert into public.sabotages (
  event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
)
select event_id, 'zone_lockout', team_b, array[zone_id], 'active',
  now(), now() + interval '5 minutes'
from rt_ids;

insert into public.audit_log (actor_uid, action, payload)
select volunteer_uid, 'riddle.exited',
  jsonb_build_object(
    'staff_id', volunteer_staff,
    'team_id', team_a,
    'session_id', session_a
  )
from rt_ids;

-- guards ---------------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_a_uid from rt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format(
    'select public.rpc_admin_reset_team(%L, 42, %L)',
    (select team_a from rt_ids), 'Team A'
  ),
  'P0001', 'not_admin', 'a team cannot reset another team'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from rt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format(
    'select public.rpc_admin_reset_team(%L, 42, %L)',
    (select team_a from rt_ids), 'wrong'
  ),
  'P0001', 'confirm_mismatch', 'the team name is required'
);

select throws_ok(
  format(
    'select public.rpc_admin_reset_team(%L, -1, %L)',
    (select team_a from rt_ids), 'Team A'
  ),
  'P0001', 'starting_energy_required', 'the starting energy must be non-negative'
);

-- reset team A while team B has an active sabotage ----------------------
create temp table reset_a as
select public.rpc_admin_reset_team(
  (select team_a from rt_ids), 42, 'Team A'
) as j;

select is((select points_cached from public.teams where id = (select team_a from rt_ids)), 0,
  'team A points reset');
select is((select energy_cached from public.teams where id = (select team_a from rt_ids)), 42,
  'team A energy resets to the chosen value');
select is((select is_imposter from public.teams where id = (select team_a from rt_ids)), false,
  'team A imposter marker clears');
select is((select count(*)::int from public.riddle_sessions where team_id = (select team_a from rt_ids)), 0,
  'team A sessions clear');
select is((select count(*)::int from public.checkins where team_id = (select team_a from rt_ids)), 0,
  'team A check-ins clear');
select is((select count(*)::int from public.finish_claims where team_id = (select team_a from rt_ids)), 0,
  'team A finish claims clear');
select is((select count(*)::int from public.team_items where team_id = (select team_a from rt_ids)), 0,
  'team A inventory clears');
select is((select count(*)::int from public.score_ledger where team_id = (select team_a from rt_ids)), 0,
  'team A score ledger clears');
select is((select count(*)::int from public.energy_ledger where team_id = (select team_a from rt_ids)), 0,
  'team A energy ledger clears');
select is((select count(*)::int from public.positions where team_id = (select team_a from rt_ids)), 0,
  'team A position clears');
select is((select count(*)::int from public.zone_visits where team_id = (select team_a from rt_ids)), 0,
  'team A zone visits clear');
select is((select count(*)::int from public.task_reveals where team_id = (select team_a from rt_ids)), 0,
  'team A reveals clear');
select is((select count(*)::int from public.lootbox_claims where team_id = (select team_a from rt_ids)), 0,
  'team A lootbox claims clear');
select is((select status from public.lootboxes where id = (select lootbox_id from rt_ids)), 'available',
  'the released lootbox becomes available');
select is((select count(*)::int from public.lootbox_gate_passes where team_id = (select team_a from rt_ids)), 0,
  'team A lootbox gate passes clear');
select is((select points_cached from public.teams where id = (select team_b from rt_ids)), 60,
  'team B points stay');
select is((select count(*)::int from public.riddle_sessions where team_id = (select team_b from rt_ids)), 1,
  'team B sessions stay');
select is((select count(*)::int from public.team_items where team_id = (select team_b from rt_ids)), 1,
  'team B inventory stays');
select is((select count(*)::int from public.positions where team_id = (select team_b from rt_ids)), 1,
  'team B position stays');
select is((
  select count(*)::int from public.audit_log where action = 'admin.reset_team'
), 1, 'the team reset is audited');

-- audit actor naming ---------------------------------------------------
create temp table audit_rows as
select public.rpc_admin_audit(100) as j;

select is((
  select elem ->> 'actor_name'
  from jsonb_array_elements((select j from audit_rows)) elem
  where elem ->> 'action' = 'riddle.exited'
  limit 1
), 'Exit Volunteer', 'the exit audit names the volunteer');
select is((
  select elem ->> 'actor_role'
  from jsonb_array_elements((select j from audit_rows)) elem
  where elem ->> 'action' = 'riddle.exited'
  limit 1
), 'volunteer', 'the exit audit names the volunteer role');

-- an active sabotage blocks that team's reset --------------------------
select throws_ok(
  format(
    'select public.rpc_admin_reset_team(%L, 42, %L)',
    (select team_b from rt_ids), 'Team B'
  ),
  'P0001', 'sabotage_active', 'a team with an active sabotage cannot reset'
);

select * from finish();
rollback;
