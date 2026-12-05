begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(66);

create temp table lb_ids (
  team_a_uid uuid,
  team_b_uid uuid,
  event_id uuid,
  zone1 uuid,
  zone2 uuid,
  team_a uuid,
  team_b uuid,
  energy_close uuid,
  far uuid,
  gate uuid,
  points uuid,
  rush uuid,
  imp_locked uuid,
  imp_ready uuid,
  imp_already uuid,
  dormant uuid,
  arrival uuid,
  other uuid
) on commit drop;

insert into lb_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'loot-a@taskops.test',
  extensions.crypt('LootA-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'loot-b@taskops.test',
  extensions.crypt('LootB-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update lb_ids
set team_a_uid = (select id from auth.users where email = 'loot-a@taskops.test'),
    team_b_uid = (select id from auth.users where email = 'loot-b@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Lootbox Test', 'live', now() - interval '30 minutes', 'UTC');

update lb_ids
set event_id = (select id from public.events where name = 'Lootbox Test');

insert into public.game_config (event_id, key, value)
select event_id, 'lootbox_claim_radius_m', '40'::jsonb from lb_ids
union all
select event_id, 'imposter_unlock_minute', '20'::jsonb from lb_ids
union all
select event_id, 'lootbox_spawns',
  '[{"lat":12.9705,"lng":77.5930,"tier":"common"},
    {"lat":12.9706,"lng":77.5935,"tier":"rare"}]'::jsonb
from lb_ids
union all
select event_id, 'lootbox_drop_tables',
  '{"common":[{"kind":"energy","amount":25,"weight":100}],
    "rare":[{"kind":"points","amount":25,"weight":100}],
    "default":[{"kind":"energy","amount":25,"weight":100}]}'::jsonb
from lb_ids;

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'Loot Zone 1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from lb_ids
union all
select event_id, 1, 0, 'Loot Zone 2',
  extensions.st_geomfromtext(
    'POLYGON((77.5962 12.9705, 77.5994 12.9705, 77.5994 12.9727, 77.5962 12.9727, 77.5962 12.9705))',
    4326
  ),
  extensions.st_point(77.5978, 12.9716)::extensions.geography
from lb_ids;

update lb_ids
set zone1 = (select id from public.zones where label = 'Loot Zone 1'),
    zone2 = (select id from public.zones where label = 'Loot Zone 2');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Loot Team A', 'loot team a',
       'loot-a@teams.taskops.example', team_a_uid, '#3FA9F5'
from lb_ids
union all
select event_id, 'Loot Team B', 'loot team b',
       'loot-b@teams.taskops.example', team_b_uid, '#F5A623'
from lb_ids;

update lb_ids
set team_a = (select id from public.teams where name = 'Loot Team A'),
    team_b = (select id from public.teams where name = 'Loot Team B');

update public.teams
set points_cached = 10, energy_cached = 100
where id in ((select team_a from lb_ids), (select team_b from lb_ids));

insert into public.positions (team_id, geom, zone_q, zone_r, source, updated_at)
select team_a,
       extensions.st_point(77.5946, 12.9716)::extensions.geography,
       0, 0, 'test', now()
from lb_ids;

-- schema -------------------------------------------------------------------
select has_table('public', 'lootbox_gate_passes', 'gate passes table exists');
select has_column(
  'public', 'lootboxes', 'gate_id', 'lootboxes carry a gate id'
);
select has_column(
  'public', 'lootbox_claims', 'idempotency_key',
  'claims carry an idempotency key'
);
select has_index(
  'public', 'lootbox_claims', 'lootbox_claims_team_idempotency_key',
  'a team key can claim only once'
);
select has_pk(
  'public', 'lootbox_gate_passes', 'gate passes are unique per box and team'
);
select ok(
  (select relrowsecurity from pg_class
   where oid = 'public.lootbox_gate_passes'::regclass),
  'gate passes have RLS enabled'
);

-- spawn --------------------------------------------------------------------
create temp table spawn_one on commit drop as
select public.spawn_lootboxes((select event_id from lb_ids)) as j;

select is(
  (select (j ->> 'spawned')::int from spawn_one), 2,
  'spawns both configured points'
);
select is(
  (select count(*)::int from public.lootboxes
   where event_id = (select event_id from lb_ids)), 2,
  'the event has two lootboxes after the first spawn'
);

create temp table spawn_two on commit drop as
select public.spawn_lootboxes((select event_id from lb_ids)) as j;

select is(
  (select (j ->> 'spawned')::int from spawn_two), 0,
  'a repeated spawn adds nothing'
);
select is(
  (select count(*)::int from public.lootboxes
   where event_id = (select event_id from lb_ids)), 2,
  'the repeated spawn keeps the same two lootboxes'
);

-- deterministic fixture boxes ---------------------------------------------
insert into public.lootboxes (
  event_id, zone_id, geom, tier, status, gate_id, drop_table
)
select
  id.event_id,
  case when v.zone = 'zone2' then id.zone2 else id.zone1 end,
  extensions.st_setsrid(
    extensions.st_makepoint(v.lng, v.lat), 4326
  )::extensions.geography,
  v.tier,
  v.status::public.lootbox_status,
  v.gate_id,
  v.drop_table::jsonb
from lb_ids id
cross join (values
  (77.5946, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"close","kind":"energy","amount":25,"weight":100}]'),
  (77.5956, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"far","kind":"energy","amount":25,"weight":100}]'),
  (77.5947, 12.9716, 'common', 'available', 'gate-demo', 'zone1',
   '[{"label":"gate","kind":"energy","amount":25,"weight":100}]'),
  (77.5948, 12.9716, 'rare', 'available', null, 'zone1',
   '[{"label":"points","kind":"points","amount":25,"weight":100}]'),
  (77.5949, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"rush","kind":"energy","amount":25,"weight":100}]'),
  (77.59461, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"imp_locked","kind":"imposter","amount":1,"weight":100}]'),
  (77.59462, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"imp_ready","kind":"imposter","amount":1,"weight":100}]'),
  (77.59463, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"imp_already","kind":"imposter","amount":1,"weight":100}]'),
  (77.5950, 12.9716, 'common', 'dormant', null, 'zone1',
   '[{"label":"dormant","kind":"energy","amount":25,"weight":100}]'),
  (77.5951, 12.9716, 'common', 'available', null, 'zone1',
   '[{"label":"arrival","kind":"energy","amount":25,"weight":100}]'),
  (77.5978, 12.9716, 'common', 'available', null, 'zone2',
   '[{"label":"other","kind":"energy","amount":25,"weight":100}]')
) as v(lng, lat, tier, status, gate_id, zone, drop_table);

update lb_ids
set energy_close = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'close'),
    far = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'far'),
    gate = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'gate'),
    points = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'points'),
    rush = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'rush'),
    imp_locked = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'imp_locked'),
    imp_ready = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'imp_ready'),
    imp_already = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'imp_already'),
    dormant = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'dormant'),
    arrival = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'arrival'),
    other = (select id from public.lootboxes where drop_table -> 0 ->> 'label' = 'other');

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_a_uid from lb_ids), 'role', 'authenticated'
  )::text,
  true
);

create temp table snap_before on commit drop as
select public.rpc_event_snapshot() as j;

create temp table snap_before_elements on commit drop as
select elem
from snap_before, jsonb_array_elements(snap_before.j -> 'lootboxes') elem;

-- snapshot before claims ---------------------------------------------------
select is(
  jsonb_typeof((select j -> 'lootboxes' from snap_before)), 'array',
  'the snapshot lootboxes value is an array'
);
select ok(
  (select
    elem ? 'id' and elem ? 'status' and elem ? 'tier' and elem ? 'lat'
    and elem ? 'lng' and elem ? 'distance_m' and elem ? 'claim_radius_m'
    and elem ? 'in_range' and elem ? 'gate_required' and elem ? 'gate_passed'
    and elem ? 'claimed_by_team_id' and elem ? 'claimed_by_name'
    and elem ? 'claimed_at'
   from snap_before_elements
   where elem ->> 'id' = (select energy_close from lb_ids)::text),
  'every lootbox snapshot field is present'
);
select is((
  select elem ->> 'status'
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'available', 'the close box is available');

select is((
  select elem ->> 'tier'
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'common', 'the close box carries its tier');

select ok((
  select (elem ->> 'distance_m')::numeric is not null
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'the close box carries a distance');

select is((
  select (elem ->> 'claim_radius_m')::numeric
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 40::numeric, 'the snapshot carries the claim radius');

select is((
  select elem ->> 'in_range'
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'true', 'the close box is in range');

select is((
  select elem ->> 'gate_required'
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'false', 'the close box has no gate');

select is((
  select elem ->> 'gate_passed'
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'false', 'the close box has no gate pass');

select ok((
  select elem -> 'claimed_by_team_id' = 'null'::jsonb
     and elem -> 'claimed_by_name' = 'null'::jsonb
     and elem -> 'claimed_at' = 'null'::jsonb
  from snap_before_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'an unclaimed box has null holder fields');

select is((
  select count(*)::int from snap_before_elements
  where elem ->> 'id' = (select other from lb_ids)::text
), 0, 'a box in another zone is filtered out');

-- no position -------------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_b_uid from lb_ids), 'role', 'authenticated'
  )::text,
  true
);

create temp table snap_no_pos on commit drop as
select public.rpc_event_snapshot() as j;

select is(
  jsonb_array_length((select j -> 'lootboxes' from snap_no_pos)), 0,
  'no position returns no lootboxes'
);

select is((
  select public.rpc_open_lootbox(
    (select arrival from lb_ids), 'key-arrival'
  ) ->> 'error'
), 'arrival_required', 'opening without a position asks for arrival');

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_a_uid from lb_ids), 'role', 'authenticated'
  )::text,
  true
);

select ok((
  select (j ? 'seq') and (j ? 'server_time') and (j ? 'event')
     and (j ? 'team') and (j ? 'session') and (j ? 'paused_sessions')
     and (j ? 'zones') and (j ? 'tasks') and (j ? 'blackouts')
     and (j ? 'meltdown') and (j ? 'lootboxes') and (j ? 'shop')
     and (j ? 'leaderboard')
  from snap_before
), 'the snapshot preserves every other key');

-- energy claim ------------------------------------------------------------
create temp table open_energy on commit drop as
select public.rpc_open_lootbox(
  (select energy_close from lb_ids), 'key-energy'
) as j;

select is((select j -> 'reward' ->> 'kind' from open_energy), 'energy',
  'the close box rolls energy');
select is(
  (select (j -> 'reward' ->> 'amount')::int from open_energy), 25,
  'the energy reward is the rolled amount'
);
select is(
  (select (j ->> 'energy')::int from open_energy), 125,
  'the returned energy includes the reward'
);
select is((
  select count(*)::int from public.energy_ledger
  where team_id = (select team_a from lb_ids)
    and ref_id = (select energy_close from lb_ids)
    and reason = 'lootbox_energy'
    and delta = 25
), 1, 'the energy award is in the ledger');
select is((
  select energy_cached from public.teams
  where id = (select team_a from lb_ids)
), 125, 'the cached energy is updated');
select ok((
  select team_id = (select team_a from lb_ids)
     and reward_kind = 'energy'
     and reward_amount = 25
     and idempotency_key = 'key-energy'
  from public.lootbox_claims
  where lootbox_id = (select energy_close from lb_ids)
), 'the claim row stores the reward and key');
select is((
  select status::text from public.lootboxes
  where id = (select energy_close from lb_ids)
), 'looted', 'the box is marked looted');
select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from lb_ids)
    and topic = 'ev:' || (select event_id from lb_ids)::text
      || ':team:' || (select team_a from lb_ids)::text
    and payload ->> 'kind' = 'lootbox.opened'
    and payload ->> 'lootbox_id' = (select energy_close from lb_ids)::text
), 1, 'the team topic hears lootbox.opened');
select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from lb_ids)
    and topic = 'ev:' || (select event_id from lb_ids)::text || ':public'
    and payload ->> 'kind' = 'lootbox.looted'
    and payload ->> 'lootbox_id' = (select energy_close from lb_ids)::text
), 1, 'the public topic hears lootbox.looted');

create temp table replay on commit drop as
select public.rpc_open_lootbox(
  (select energy_close from lb_ids), 'key-energy'
) as j;

select is(
  (select (j -> 'reward' ->> 'amount')::int from replay), 25,
  'a key replay returns the stored reward'
);
select is(
  (select (j ->> 'energy')::int from replay), 125,
  'a key replay returns current balances'
);
select is((
  select count(*)::int from public.energy_ledger
  where team_id = (select team_a from lb_ids)
    and ref_id = (select energy_close from lb_ids)
), 1, 'a key replay does not award twice');

create temp table second_key on commit drop as
select public.rpc_open_lootbox(
  (select energy_close from lb_ids), 'key-energy-second'
) as j;

select is(
  (select (j -> 'reward' ->> 'amount')::int from second_key), 25,
  'the same team gets the stored reward for a new key'
);
select is((
  select count(*)::int from public.energy_ledger
  where team_id = (select team_a from lb_ids)
    and ref_id = (select energy_close from lb_ids)
), 1, 'the same team cannot claim twice');

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_b_uid from lb_ids), 'role', 'authenticated'
  )::text,
  true
);

select throws_ok(
  format(
    'select public.rpc_open_lootbox(%L, %L)',
    (select energy_close from lb_ids), 'key-b'
  ),
  'P0001', 'already_looted', 'another team cannot claim a looted box'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_a_uid from lb_ids), 'role', 'authenticated'
  )::text,
  true
);

-- distance, phase, dormant, empty key -------------------------------------
select is((
  select public.rpc_open_lootbox((select far from lb_ids), 'key-far') ->> 'error'
), 'lootbox_too_far', 'a box outside the radius is refused');

update public.events
set phase = 'lobby'
where id = (select event_id from lb_ids);

select throws_ok(
  format(
    'select public.rpc_open_lootbox(%L, %L)',
    (select far from lb_ids), 'key-phase'
  ),
  'P0001', 'event_not_live', 'a non-live phase refuses to open'
);

update public.events
set phase = 'live'
where id = (select event_id from lb_ids);

select is((
  select public.rpc_open_lootbox(
    (select dormant from lb_ids), 'key-dormant'
  ) ->> 'error'
), 'lootbox_unavailable', 'a dormant box is unavailable');

select throws_ok(
  format(
    'select public.rpc_open_lootbox(%L, %L)',
    (select far from lb_ids), ''
  ),
  'P0001', 'idempotency_key_required', 'an empty key is refused'
);

-- gate ---------------------------------------------------------------------
select is((
  select public.rpc_open_lootbox((select gate from lb_ids), 'key-gate-before')
    ->> 'error'
), 'gate_required', 'a gated box needs its gate first');

create temp table gate_pass on commit drop as
select public.rpc_lootbox_gate_passed((select gate from lb_ids), 12) as j;

select ok(
  (select (j ->> 'gate_passed_at') is not null from gate_pass),
  'the gate pass returns a timestamp'
);
select is((
  select count(*)::int from public.lootbox_gate_passes
  where lootbox_id = (select gate from lb_ids)
    and team_id = (select team_a from lb_ids)
), 1, 'the gate pass is stored once');

create temp table open_gate on commit drop as
select public.rpc_open_lootbox((select gate from lb_ids), 'key-gate') as j;

select ok(
  (select j -> 'reward' ->> 'kind' = 'energy'
      and (j -> 'reward' ->> 'amount')::int = 25
   from open_gate),
  'the gated box then opens for energy'
);
select is(
  (select (j ->> 'energy')::int from open_gate), 150,
  'the second energy reward is added to the balance'
);
select throws_ok(
  format(
    'select public.rpc_lootbox_gate_passed(%L)',
    (select energy_close from lb_ids)
  ),
  'P0001', 'gate_not_required', 'a box without a gate rejects a gate pass'
);

-- points -------------------------------------------------------------------
create temp table open_points on commit drop as
select public.rpc_open_lootbox((select points from lb_ids), 'key-points') as j;

select is(
  (select j -> 'reward' ->> 'kind' from open_points), 'points',
  'a points table rolls points'
);
select is(
  (select (j -> 'reward' ->> 'amount')::int from open_points), 25,
  'the points reward is the rolled amount'
);
select is(
  (select (j ->> 'points')::int from open_points), 35,
  'the returned points include the reward'
);
select is((
  select count(*)::int from public.score_ledger
  where team_id = (select team_a from lb_ids)
    and ref_id = (select points from lb_ids)
    and reason = 'lootbox_points'
    and delta = 25
), 1, 'the points award is in the ledger');

-- rush ---------------------------------------------------------------------
update public.events
set phase = 'rush'
where id = (select event_id from lb_ids);

create temp table open_rush on commit drop as
select public.rpc_open_lootbox((select rush from lb_ids), 'key-rush') as j;

select is(
  (select (j -> 'reward' ->> 'amount')::int from open_rush), 50,
  'rush doubles the energy reward'
);
select is(
  (select (j ->> 'energy')::int from open_rush), 200,
  'the rush reward is added to the balance'
);

update public.events
set phase = 'live'
where id = (select event_id from lb_ids);

-- imposter -----------------------------------------------------------------
update public.events
set starts_at = now() - interval '5 minutes'
where id = (select event_id from lb_ids);

create temp table imp_locked on commit drop as
select public.rpc_open_lootbox((select imp_locked from lb_ids), 'key-imp-locked') as j;

select is(
  (select j -> 'reward' ->> 'kind' from imp_locked), 'energy',
  'an early imposter reward falls back to the default table'
);
select is(
  (select (j ->> 'is_imposter')::boolean from imp_locked), false,
  'an early imposter reward does not grant the power'
);

update public.events
set starts_at = now() - interval '30 minutes'
where id = (select event_id from lb_ids);

create temp table imp_ready on commit drop as
select public.rpc_open_lootbox((select imp_ready from lb_ids), 'key-imp-ready') as j;

select is(
  (select j -> 'reward' ->> 'kind' from imp_ready), 'imposter',
  'an unlocked imposter reward is granted'
);
select is(
  (select (j ->> 'is_imposter')::boolean from imp_ready), true,
  'the open result reports the imposter flag'
);
select is((
  select is_imposter from public.teams
  where id = (select team_a from lb_ids)
), true, 'the team is marked as the imposter');

create temp table imp_already on commit drop as
select public.rpc_open_lootbox(
  (select imp_already from lb_ids), 'key-imp-already'
) as j;

select is(
  (select j -> 'reward' ->> 'kind' from imp_already), 'energy',
  'an already-imposter team rolls the default table instead'
);
select is((
  select is_imposter from public.teams
  where id = (select team_a from lb_ids)
), true, 'the already-imposter flag is unchanged');

-- snapshot after claims ----------------------------------------------------
create temp table snap_after on commit drop as
select public.rpc_event_snapshot() as j;

create temp table snap_after_elements on commit drop as
select elem
from snap_after, jsonb_array_elements(snap_after.j -> 'lootboxes') elem;

select is((
  select elem ->> 'status'
  from snap_after_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'looted', 'the claimed box is looted in the snapshot');

select ok((
  select elem ->> 'claimed_by_team_id' = (select team_a from lb_ids)::text
     and elem ->> 'claimed_by_name' = 'Loot Team A'
     and elem ->> 'claimed_at' is not null
  from snap_after_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'the snapshot names the holder and claim time');

select is((
  select elem ->> 'gate_passed'
  from snap_after_elements
  where elem ->> 'id' = (select gate from lb_ids)::text
), 'true', 'the snapshot carries the gate pass');

select ok((
  select elem ->> 'in_range' = 'true'
     and (elem ->> 'distance_m')::numeric <= 40
     and (elem ->> 'claim_radius_m')::numeric = 40
  from snap_after_elements
  where elem ->> 'id' = (select energy_close from lb_ids)::text
), 'the snapshot keeps range fields after the claim');

select * from finish();
rollback;
