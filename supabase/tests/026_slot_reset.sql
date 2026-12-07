begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(40);

create temp table sr_ids (
  admin_uid uuid,
  team_uid uuid,
  event_id uuid,
  team_id uuid,
  zone_id uuid,
  station_id uuid,
  task_id uuid,
  lootbox_id uuid,
  session_id uuid,
  sabotage_id uuid,
  meltdown_id uuid
) on commit drop;

insert into sr_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sr-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'sr-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
);

update sr_ids
set team_uid = (select id from auth.users where email = 'sr-team@taskops.test'),
    admin_uid = (select id from auth.users where email = 'sr-admin@taskops.test');

insert into public.events (name, phase, starts_at, ends_at, timezone)
values ('Slot Reset Test', 'live', now() - interval '1 hour', now() + interval '1 hour', 'UTC');

update sr_ids set event_id = (select id from public.events where name = 'Slot Reset Test');

select public.generate_zone_grid(event_id, 12.9716, 77.5946, 120, 3) from sr_ids;

update sr_ids
set zone_id = (
  select id from public.zones
  where event_id = (select event_id from sr_ids)
  order by q, r limit 1
);

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null, 'Slot Reset Admin' from sr_ids;

insert into public.teams (
  event_id, name, login_name, login_email, auth_uid, color,
  points_cached, energy_cached, is_imposter, shield_until,
  shield_used_at, shield_used_sabotage_id
)
select event_id, 'Slot Team', 'slot-team', 'sr-team@teams.taskops.example',
  team_uid, '#3FA9F5', 50, 10, true, now() + interval '10 minutes',
  now(), gen_random_uuid()
from sr_ids;

update sr_ids set team_id = (select id from public.teams where name = 'Slot Team');

insert into public.stations (event_id, name, geom)
select sr_ids.event_id, 'Slot Station', z.center
from sr_ids join public.zones z on z.id = sr_ids.zone_id;

update sr_ids
set station_id = (
  select id from public.stations
  where event_id = (select event_id from sr_ids) and name = 'Slot Station'
);

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, base_points, geom, arrival_radius_m,
  hidden_until
)
select sr_ids.event_id, sr_ids.zone_id, sr_ids.station_id, 'Slot riddle', 100,
  z.center, 40, now() + interval '1 hour'
from sr_ids join public.zones z on z.id = sr_ids.zone_id;

update sr_ids set task_id = (select id from public.tasks where event_id = (select event_id from sr_ids));

insert into public.lootboxes (event_id, zone_id, geom, tier, status, drop_table)
select sr_ids.event_id, sr_ids.zone_id, z.center, 'common', 'looted', '{}'::jsonb
from sr_ids join public.zones z on z.id = sr_ids.zone_id;

update sr_ids set lootbox_id = (select id from public.lootboxes where event_id = (select event_id from sr_ids));

insert into public.riddle_sessions (event_id, team_id, task_id, state, entered_at, finished_at)
select event_id, team_id, task_id, 'finished', now() - interval '20 minutes', now() - interval '10 minutes'
from sr_ids;

update sr_ids set session_id = (select id from public.riddle_sessions where event_id = (select event_id from sr_ids));

insert into public.riddle_intervals (session_id, started_at, ended_at, closed_by)
select session_id, now() - interval '20 minutes', now() - interval '10 minutes', 'finish'
from sr_ids;

insert into public.checkins (
  event_id, team_id, task_id, station_id, session_id,
  elapsed_seconds, quality, base_awarded, time_mult, rush_mult, energy_awarded
)
select event_id, team_id, task_id, station_id, session_id,
  60, 'good', 100, 1, 1, 50
from sr_ids;

insert into public.finish_claims (code, session_id, team_id, task_id)
select 'TO5|SLOTRESET', session_id, team_id, task_id from sr_ids;

insert into public.score_ledger (team_id, delta, reason)
select team_id, 50, 'slot_test' from sr_ids;

insert into public.energy_ledger (team_id, delta, reason)
select team_id, 10, 'slot_test' from sr_ids;

insert into public.task_reveals (team_id, task_id)
select team_id, task_id from sr_ids;

insert into public.zone_visits (team_id, zone_id, first_visited_at)
select team_id, zone_id, now() - interval '15 minutes' from sr_ids;

insert into public.positions (team_id, geom, accuracy_m, source, updated_at)
select sr_ids.team_id, z.center, 5, 'test', now()
from sr_ids join public.zones z on z.id = sr_ids.zone_id;

insert into public.sabotages (
  event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at, resolved_at
)
select event_id, 'reactor', team_id, '{}'::uuid[], 'resolved',
  now() - interval '30 minutes', now() - interval '5 minutes', now() - interval '10 minutes'
from sr_ids;

update sr_ids set sabotage_id = (select id from public.sabotages where event_id = (select event_id from sr_ids));

insert into public.meltdowns (sabotage_id, started_at, expires_at, state, penalty_pct)
select sabotage_id, now() - interval '30 minutes', now() - interval '5 minutes', 'resolved', 25
from sr_ids;

update sr_ids set meltdown_id = (select id from public.meltdowns where sabotage_id = (select sabotage_id from sr_ids));

insert into public.zone_blackouts (event_id, zone_ids, starts_at, ends_at, reason)
select event_id, array[zone_id], now() - interval '30 minutes', now() + interval '30 minutes', 'sabotage'
from sr_ids;

update public.zones set blackout_until = now() + interval '30 minutes'
where id = (select zone_id from sr_ids);

insert into public.lootbox_claims (lootbox_id, team_id, reward_kind, reward_amount)
select lootbox_id, team_id, 'points', 25 from sr_ids;

insert into public.lootbox_gate_passes (lootbox_id, team_id)
select lootbox_id, team_id from sr_ids;

insert into public.radar_scans (team_id, result, active, expires_at)
select team_id, '{}'::jsonb, true, now() + interval '5 minutes' from sr_ids;

insert into public.shop_purchases (team_id, item_code, cost, idempotency_key)
select team_id, 'hint', 20, 'slot-shop' from sr_ids;

insert into public.item_uses (team_id, item_code, idempotency_key)
select team_id, 'hint', 'slot-use' from sr_ids;

insert into public.team_items (team_id, item_code, qty)
select team_id, 'hint', 1 from sr_ids;

insert into public.broadcast_outbox (event_id, topic, payload)
select event_id, 'ev:' || event_id::text || ':public', '{"kind":"slot.test"}'::jsonb
from sr_ids;

-- guards ---------------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from sr_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format(
    'select public.rpc_admin_reset_slot(%L, now() + interval ''1 hour'', 42, %L)',
    (select event_id from sr_ids), 'Slot Reset Test'
  ),
  'P0001', 'not_admin', 'a team cannot reset the slot'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from sr_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format(
    'select public.rpc_admin_reset_slot(%L, now() + interval ''1 hour'', 42, %L)',
    (select event_id from sr_ids), 'wrong'
  ),
  'P0001', 'confirm_mismatch', 'the event name is required'
);

update public.events set phase = 'lobby' where id = (select event_id from sr_ids);

select throws_ok(
  format(
    'select public.rpc_admin_reset_slot(%L, now() + interval ''1 hour'', 42, %L)',
    (select event_id from sr_ids), 'Slot Reset Test'
  ),
  'P0001', 'slot_not_started', 'a lobby cannot be reset'
);

update public.events set phase = 'live' where id = (select event_id from sr_ids);

select throws_ok(
  format(
    'select public.rpc_admin_reset_slot(%L, null, 42, %L)',
    (select event_id from sr_ids), 'Slot Reset Test'
  ),
  'P0001', 'starts_at_required', 'the next start time is required'
);

select throws_ok(
  format(
    'select public.rpc_admin_reset_slot(%L, now() + interval ''1 hour'', -1, %L)',
    (select event_id from sr_ids), 'Slot Reset Test'
  ),
  'P0001', 'starting_energy_required', 'the starting energy must be non-negative'
);

-- reset slot 1 ---------------------------------------------------------
create temp table reset1 as
select public.rpc_admin_reset_slot(
  (select event_id from sr_ids), now() + interval '1 hour', 42, 'Slot Reset Test'
) as j;

select is((select (j ->> 'archived_slot')::int from reset1), 1, 'slot 1 is archived');
select is((select (j ->> 'next_slot')::int from reset1), 2, 'the event advances to slot 2');
select is((
  select count(*)::int from public.event_slot_archives
  where event_id = (select event_id from sr_ids)
), 1, 'one slot archive exists');
select is((
  select payload #>> '{teams,0,points}' from public.event_slot_archives
  where event_id = (select event_id from sr_ids) and slot_no = 1
), '50', 'the archive keeps the slot points');
select is((select points_cached from public.teams where id = (select team_id from sr_ids)), 0,
  'team points reset');
select is((select energy_cached from public.teams where id = (select team_id from sr_ids)), 42,
  'team energy resets to the chosen value');
select is((select is_imposter from public.teams where id = (select team_id from sr_ids)), false,
  'the imposter marker clears');
select is((select shield_until from public.teams where id = (select team_id from sr_ids)), null,
  'the shield clears');
select is((select shield_used_at from public.teams where id = (select team_id from sr_ids)), null,
  'the shield-used marker clears');
select is((select status from public.lootboxes where id = (select lootbox_id from sr_ids)), 'available',
  'lootboxes return to available');
select is((select count(*)::int from public.lootbox_claims where lootbox_id = (select lootbox_id from sr_ids)), 0,
  'lootbox claims clear');
select is((select count(*)::int from public.lootbox_gate_passes where lootbox_id = (select lootbox_id from sr_ids)), 0,
  'lootbox gate passes clear');
select is((select count(*)::int from public.checkins where event_id = (select event_id from sr_ids)), 0,
  'check-ins clear');
select is((select count(*)::int from public.riddle_sessions where event_id = (select event_id from sr_ids)), 0,
  'sessions clear');
select is((select count(*)::int from public.team_items where team_id = (select team_id from sr_ids)), 0,
  'inventory clears');
select is((select count(*)::int from public.positions where team_id = (select team_id from sr_ids)), 0,
  'positions clear');
select is((select count(*)::int from public.zone_visits where team_id = (select team_id from sr_ids)), 0,
  'zone visits clear');
select is((select count(*)::int from public.task_reveals where team_id = (select team_id from sr_ids)), 0,
  'task reveals clear');
select is((select count(*)::int from public.zone_blackouts where event_id = (select event_id from sr_ids)), 0,
  'blackouts clear');
select is((select count(*)::int from public.sabotages where event_id = (select event_id from sr_ids)), 0,
  'sabotages clear');
select is((select count(*)::int from public.meltdowns where sabotage_id = (select sabotage_id from sr_ids)), 0,
  'meltdowns clear');
select is((select count(*)::int from public.score_ledger where team_id = (select team_id from sr_ids)), 0,
  'score ledger clears');
select is((select count(*)::int from public.energy_ledger where team_id = (select team_id from sr_ids)), 0,
  'energy ledger clears');
select is((select hidden_until from public.tasks where id = (select task_id from sr_ids)), null,
  'task hiding clears');
select is((select phase from public.events where id = (select event_id from sr_ids)), 'lobby',
  'the event returns to lobby');
select is((select current_slot from public.events where id = (select event_id from sr_ids)), 2,
  'the event reports slot 2');
select is((
  select ends_at - starts_at from public.events where id = (select event_id from sr_ids)
), interval '2 hours', 'the event duration is preserved');
select is((
  select count(*)::int from public.audit_log where action = 'admin.reset_slot'
), 1, 'the reset is audited');
select is((
  select jsonb_array_length(public.rpc_admin_slot_archives((select event_id from sr_ids)))
), 1, 'the archive list exposes slot 1');
select is((
  select public.rpc_admin_slot_archive((select event_id from sr_ids), 1) #>> '{teams,0,points}'
), '50', 'the slot archive payload is readable');

select throws_ok(
  format(
    'select public.rpc_admin_reset_slot(%L, now() + interval ''2 hours'', 42, %L)',
    (select event_id from sr_ids), 'Slot Reset Test'
  ),
  'P0001', 'slot_not_started', 'a second reset before starting slot 2 is refused'
);

-- slot 2 reset ---------------------------------------------------------
update public.events set phase = 'live' where id = (select event_id from sr_ids);

insert into public.score_ledger (team_id, delta, reason)
select team_id, 10, 'slot2_test' from sr_ids;

create temp table reset2 as
select public.rpc_admin_reset_slot(
  (select event_id from sr_ids), now() + interval '2 hours', 30, 'Slot Reset Test'
) as j;

select is((select (j ->> 'archived_slot')::int from reset2), 2, 'slot 2 is archived');
select is((select current_slot from public.events where id = (select event_id from sr_ids)), 3,
  'the event advances to slot 3');
select is((
  select count(*)::int from public.event_slot_archives
  where event_id = (select event_id from sr_ids)
), 2, 'two slot archives exist');
select is((
  select payload #>> '{score_ledger,0,delta}' from public.event_slot_archives
  where event_id = (select event_id from sr_ids) and slot_no = 2
), '10', 'the second archive keeps its ledger');

select * from finish();
rollback;
