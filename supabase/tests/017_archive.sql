begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(20);

create temp table ar_ids (
  admin_uid uuid,
  team_uid uuid,
  event_id uuid,
  team_id uuid,
  zone_id uuid,
  station_id uuid,
  task_id uuid,
  session_id uuid,
  sabotage_id uuid,
  meltdown_id uuid,
  site_id uuid,
  lootbox_id uuid
) on commit drop;

insert into ar_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'ar-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'ar-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update ar_ids
set admin_uid = (select id from auth.users where email = 'ar-admin@taskops.test'),
    team_uid = (select id from auth.users where email = 'ar-team@taskops.test');

insert into public.events (name, phase, starts_at, ends_at, timezone)
values (
  'Archive Test', 'live',
  now() - interval '3 hours', now() - interval '1 hour', 'UTC'
);

update ar_ids set event_id = (select id from public.events where name = 'Archive Test');

insert into public.game_config (event_id, key, value)
select event_id, 'meltdown_duration_s', '480'::jsonb from ar_ids;

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Archive Team', 'archive', 'ar-team@teams.taskops.example', team_uid, '#3FA9F5'
from ar_ids;

update ar_ids set team_id = (select id from public.teams where name = 'Archive Team');

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null, 'Archive Admin' from ar_ids;

select public.generate_zone_grid(event_id, 12.9716, 77.5946, 120, 3) from ar_ids;

update ar_ids
set zone_id = (
  select id from public.zones
  where event_id = (select event_id from ar_ids)
  order by q, r limit 1
);

insert into public.stations (event_id, name, geom)
select ar_ids.event_id, 'Archive Station', z.center
from ar_ids
join public.zones z on z.id = ar_ids.zone_id;

update ar_ids
set station_id = (
  select id from public.stations
  where event_id = (select event_id from ar_ids) and name = 'Archive Station'
);

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m
)
select ar_ids.event_id, ar_ids.zone_id, ar_ids.station_id,
  'Archive riddle', 100, z.center, 40
from ar_ids
join public.zones z on z.id = ar_ids.zone_id;

update ar_ids
set task_id = (
  select id from public.tasks
  where event_id = (select event_id from ar_ids) limit 1
);

insert into public.riddle_sessions (
  event_id, team_id, task_id, state, entered_at, finished_at
)
select event_id, team_id, task_id, 'finished',
  now() - interval '2 hours', now() - interval '1 hour'
from ar_ids
returning id;

update ar_ids
set session_id = (select id from public.riddle_sessions where event_id = (select event_id from ar_ids));

insert into public.riddle_intervals (session_id, started_at, ended_at, closed_by)
select session_id, now() - interval '2 hours', now() - interval '1 hour', 'finish'
from ar_ids;

insert into public.checkins (
  event_id, team_id, task_id, station_id, session_id,
  elapsed_seconds, quality, base_awarded, time_mult, rush_mult, energy_awarded
)
select event_id, team_id, task_id, station_id, session_id,
  60, 'good', 100, 1, 1, 50
from ar_ids;

insert into public.finish_claims (code, session_id, team_id, task_id)
select 'TO5|ARCHIVE', session_id, team_id, task_id from ar_ids;

insert into public.score_ledger (team_id, delta, reason)
select team_id, 100, 'archive_test' from ar_ids;

insert into public.energy_ledger (team_id, delta, reason)
select team_id, 50, 'archive_test' from ar_ids;

insert into public.task_reveals (team_id, task_id)
select team_id, task_id from ar_ids;

insert into public.positions (team_id, geom, accuracy_m, source, updated_at)
select ar_ids.team_id, z.center, 5, 'test', now()
from ar_ids
join public.zones z on z.id = ar_ids.zone_id;

insert into public.sabotages (
  event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at, resolved_at
)
select event_id, 'reactor', team_id, '{}'::uuid[], 'resolved',
  now() - interval '30 minutes', now() + interval '30 minutes', now()
from ar_ids
returning id;

update ar_ids
set sabotage_id = (select id from public.sabotages where event_id = (select event_id from ar_ids));

insert into public.meltdowns (
  sabotage_id, started_at, expires_at, state, penalty_pct
)
select sabotage_id, now() - interval '30 minutes', now() + interval '30 minutes', 'resolved', 25
from ar_ids
returning id;

update ar_ids
set meltdown_id = (select id from public.meltdowns where sabotage_id = (select sabotage_id from ar_ids));

insert into public.meltdown_sites (
  meltdown_id, label, geom, qr_code, state, cleared_by_team_id, cleared_at
)
select ar_ids.meltdown_id, 'North', z.center, 'TO5M|ARCHIVE', 'green',
  ar_ids.team_id, now()
from ar_ids
join public.zones z on z.id = ar_ids.zone_id
returning id;

update ar_ids
set site_id = (select id from public.meltdown_sites where meltdown_id = (select meltdown_id from ar_ids));

insert into public.meltdown_fixes (meltdown_id, team_id, site_id)
select meltdown_id, team_id, site_id from ar_ids;

insert into public.zone_blackouts (event_id, zone_ids, starts_at, ends_at, reason)
select event_id, array[zone_id], now() - interval '30 minutes', now() + interval '30 minutes', 'sabotage'
from ar_ids;

insert into public.broadcast_outbox (event_id, topic, payload)
select event_id, 'ev:' || event_id::text || ':public', '{"kind":"archive.test"}'::jsonb
from ar_ids;

insert into public.lootboxes (event_id, zone_id, geom, tier, status, drop_table)
select ar_ids.event_id, ar_ids.zone_id, z.center, 'common', 'dormant', '{}'::jsonb
from ar_ids
join public.zones z on z.id = ar_ids.zone_id
returning id;

update ar_ids
set lootbox_id = (select id from public.lootboxes where event_id = (select event_id from ar_ids));

insert into public.lootbox_claims (lootbox_id, team_id, reward_kind, reward_amount)
select lootbox_id, team_id, 'points', 25 from ar_ids;

insert into public.radar_scans (team_id, result, active, expires_at)
select team_id, '{}'::jsonb, true, now() + interval '5 minutes' from ar_ids;

insert into public.shop_purchases (team_id, item_code, cost, idempotency_key)
select team_id, 'hint', 20, 'archive-shop' from ar_ids;

insert into public.item_uses (team_id, item_code, idempotency_key)
select team_id, 'hint', 'archive-use' from ar_ids;

insert into public.team_items (team_id, item_code, qty)
select team_id, 'hint', 1 from ar_ids;

-- archive guards -----------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from ar_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_archive_event(%L, %L)', (select event_id from ar_ids), 'Archive Test'),
  'P0001', 'not_admin', 'a team cannot archive the event'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from ar_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_archive_event(%L, %L)', (select event_id from ar_ids), 'wrong'),
  'P0001', 'confirm_mismatch', 'the event name is required'
);

update public.events set phase = 'live' where id = (select event_id from ar_ids);

select throws_ok(
  format('select public.rpc_admin_archive_event(%L, %L)', (select event_id from ar_ids), 'Archive Test'),
  'P0001', 'event_not_finished', 'a live event cannot be archived'
);

update public.events set phase = 'published' where id = (select event_id from ar_ids);

-- archive and truncate -----------------------------------------------------
create temp table archived as
select public.rpc_admin_archive_event(
  (select event_id from ar_ids), 'Archive Test'
) as j;

select is((select (j ->> 'already_archived')::boolean from archived), false,
  'the first archive is new');
select is((
  select count(*)::int from public.event_archives
  where event_id = (select event_id from ar_ids)
), 1, 'one archive row exists');
select is((
  select payload #>> '{event,name}' from public.event_archives
  where event_id = (select event_id from ar_ids)
), 'Archive Test', 'the event is in the archive');
select is((
  select payload #>> '{teams,0,name}' from public.event_archives
  where event_id = (select event_id from ar_ids)
), 'Archive Team', 'the team is in the archive');
select is((
  select jsonb_array_length(payload -> 'score_ledger') from public.event_archives
  where event_id = (select event_id from ar_ids)
), 1, 'the score ledger is archived');
select is((
  select jsonb_array_length(payload -> 'riddle_sessions') from public.event_archives
  where event_id = (select event_id from ar_ids)
), 1, 'the sessions are archived');
select is((
  select jsonb_array_length(payload -> 'sabotages') from public.event_archives
  where event_id = (select event_id from ar_ids)
), 1, 'the sabotage is archived');
select is((
  select jsonb_array_length(payload -> 'meltdown_sites') from public.event_archives
  where event_id = (select event_id from ar_ids)
), 1, 'the meltdown site is archived');
select is((
  select jsonb_array_length(payload -> 'lootbox_claims') from public.event_archives
  where event_id = (select event_id from ar_ids)
), 1, 'the lootbox claim is archived');

select is((
  select sum(n)::int from (
    select count(*) n from public.riddle_sessions where event_id = (select event_id from ar_ids)
    union all select count(*) from public.riddle_intervals where session_id = (select session_id from ar_ids)
    union all select count(*) from public.checkins where event_id = (select event_id from ar_ids)
    union all select count(*) from public.finish_claims where team_id = (select team_id from ar_ids)
    union all select count(*) from public.score_ledger where team_id = (select team_id from ar_ids)
    union all select count(*) from public.energy_ledger where team_id = (select team_id from ar_ids)
    union all select count(*) from public.task_reveals where team_id = (select team_id from ar_ids)
    union all select count(*) from public.positions where team_id = (select team_id from ar_ids)
    union all select count(*) from public.sabotages where event_id = (select event_id from ar_ids)
    union all select count(*) from public.meltdowns where id = (select meltdown_id from ar_ids)
    union all select count(*) from public.meltdown_sites where meltdown_id = (select meltdown_id from ar_ids)
    union all select count(*) from public.meltdown_fixes where meltdown_id = (select meltdown_id from ar_ids)
    union all select count(*) from public.zone_blackouts where event_id = (select event_id from ar_ids)
    union all select count(*) from public.broadcast_outbox where event_id = (select event_id from ar_ids)
    union all select count(*) from public.lootboxes where event_id = (select event_id from ar_ids)
    union all select count(*) from public.lootbox_claims where lootbox_id = (select lootbox_id from ar_ids)
    union all select count(*) from public.radar_scans where team_id = (select team_id from ar_ids)
    union all select count(*) from public.shop_purchases where team_id = (select team_id from ar_ids)
    union all select count(*) from public.item_uses where team_id = (select team_id from ar_ids)
    union all select count(*) from public.team_items where team_id = (select team_id from ar_ids)
  ) x
), 0, 'the play rows are removed');

select is((select count(*)::int from public.events where id = (select event_id from ar_ids)), 1,
  'the event remains');
select is((select count(*)::int from public.teams where id = (select team_id from ar_ids)), 1,
  'the team remains');
select is((select count(*)::int from public.tasks where id = (select task_id from ar_ids)), 1,
  'the task remains');

create temp table again as
select public.rpc_admin_archive_event(
  (select event_id from ar_ids), 'Archive Test'
) as j;

select is((select (j ->> 'already_archived')::boolean from again), true,
  'the second archive call is idempotent');
select is((select count(*)::int from public.event_archives), 1,
  'the archive is not duplicated');
select is((
  select public.rpc_admin_event_archive((select event_id from ar_ids)) #>> '{event,name}'
), 'Archive Test', 'the admin reads the archive');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from ar_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_event_archive(%L)', (select event_id from ar_ids)),
  'P0001', 'not_admin', 'a team cannot read the archive'
);

select * from finish();
rollback;
