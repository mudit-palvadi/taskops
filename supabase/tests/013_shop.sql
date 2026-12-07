begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(39);

create temp table shop_ids (
  team_uid uuid,
  event_id uuid,
  team_id uuid,
  zone_id uuid,
  station_id uuid,
  task_id uuid,
  task_no_hint uuid
) on commit drop;

insert into shop_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'shop-team@taskops.test',
  extensions.crypt('Shop-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update shop_ids
set team_uid = (select id from auth.users where email = 'shop-team@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Shop Test', 'live', now(), 'UTC')
returning id;

update shop_ids
set event_id = (select id from public.events where name = 'Shop Test');

insert into public.zones (event_id, q, r, label, geom, center)
select event_id, 0, 0, 'S1',
  extensions.st_geomfromtext(
    'POLYGON((77.5930 12.9705, 77.5962 12.9705, 77.5962 12.9727, 77.5930 12.9727, 77.5930 12.9705))',
    4326
  ),
  extensions.st_point(77.5946, 12.9716)::extensions.geography
from shop_ids;

update shop_ids
set zone_id = (select id from public.zones where label = 'S1');

insert into public.stations (event_id, name, geom)
select event_id, 'Shop Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from shop_ids;

update shop_ids
set station_id = (select id from public.stations where name = 'Shop Station');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, hint_md, base_points, geom, arrival_radius_m
)
select event_id, zone_id, station_id, 'Shop Task', 'Test hint', 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from shop_ids;

update shop_ids
set task_id = (select id from public.tasks where riddle_md = 'Shop Task');

insert into public.tasks (
  event_id, zone_id, station_id, riddle_md, hint_md, base_points, geom, arrival_radius_m
)
select event_id, zone_id, station_id, 'No Hint Task', null, 100,
       extensions.st_point(77.5946, 12.9716)::extensions.geography, 50
from shop_ids;

update shop_ids
set task_no_hint = (select id from public.tasks where riddle_md = 'No Hint Task');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Shop Team', 'shop team',
       'shop-team@teams.taskops.example', team_uid, '#3FA9F5'
from shop_ids;

update shop_ids
set team_id = (select id from public.teams where name = 'Shop Team');

insert into public.energy_ledger (team_id, delta, reason)
select team_id, 100, 'test_seed' from shop_ids;

update public.teams
set energy_cached = 100
where id = (select team_id from shop_ids);

update public.items
set cost = 40, purchase_limit = 1, config = '{"duration_s": 600}'::jsonb
where code = 'shield';

update public.items
set cost = 30, purchase_limit = null, config = '{"duration_s": 30}'::jsonb
where code = 'radar';

update public.items
set cost = 20, purchase_limit = null, config = '{}'::jsonb
where code = 'hint';

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from shop_ids), 'role', 'authenticated')::text,
  true
);

-- purchase --------------------------------------------------------------
create temp table buy_shield as
select public.rpc_purchase('shield', 'buy-shield') as j;

select is((select j ->> 'item_code' from buy_shield), 'shield', 'buys a shield');
select is((select (j ->> 'qty')::int from buy_shield), 1, 'the shield qty is one');
select is((select (j ->> 'energy')::int from buy_shield), 60, 'the shield costs 40 energy');

create temp table buy_shield_retry as
select public.rpc_purchase('shield', 'buy-shield') as j;

select is((select j ->> 'energy' from buy_shield_retry),
  (select j ->> 'energy' from buy_shield), 'a purchase retry is idempotent');

select is((
  select energy_cached from public.teams
  where id = (select team_id from shop_ids)
), 60, 'the energy cache is charged once');

select is((
  select count(*)::int from public.shop_purchases
  where team_id = (select team_id from shop_ids) and item_code = 'shield'
), 1, 'one shield purchase row exists');

select is((
  select delta from public.energy_ledger
  where team_id = (select team_id from shop_ids) and reason = 'shop_purchase'
), -40, 'the purchase writes a negative energy ledger row');

select throws_ok(
  format('select public.rpc_purchase(%L, %L)', 'shield', 'buy-shield-2'),
  'P0001', 'purchase_limit_reached', 'the shield purchase limit is enforced'
);

create temp table buy_hint as
select public.rpc_purchase('hint', 'buy-hint') as j;

select is((select (j ->> 'energy')::int from buy_hint), 40, 'the hint costs 20 energy');

create temp table buy_radar as
select public.rpc_purchase('radar', 'buy-radar') as j;

select is((select (j ->> 'energy')::int from buy_radar), 10, 'the radar costs 30 energy');

select throws_ok(
  format('select public.rpc_purchase(%L, %L)', 'hint', 'buy-hint-2'),
  'P0001', 'insufficient_energy', 'a purchase needs enough energy'
);

-- use hint --------------------------------------------------------------
create temp table use_hint as
select public.rpc_use_item(
  'hint', (select task_id::text from shop_ids), 'use-hint'
) as j;

select is((select j ->> 'effect' from use_hint), 'hint', 'uses a hint');
select is((select j ->> 'hint' from use_hint), 'Test hint', 'returns the hint text');
select is((select (j ->> 'already_used')::boolean from use_hint), false,
  'the first hint is not marked used');

create temp table use_hint_retry as
select public.rpc_use_item(
  'hint', (select task_id::text from shop_ids), 'use-hint'
) as j;

select is((select j ->> 'hint' from use_hint_retry),
  (select j ->> 'hint' from use_hint), 'a use retry returns the same hint');

create temp table use_hint_again as
select public.rpc_use_item(
  'hint', (select task_id::text from shop_ids), 'use-hint-2'
) as j;

select is((select (j ->> 'already_used')::boolean from use_hint_again), true,
  'a second hint on the same task is marked already used');

select is((
  select count(*)::int from public.item_uses
  where team_id = (select team_id from shop_ids) and item_code = 'hint'
), 1, 'the second hint does not consume another item');

select is((
  select qty from public.team_items
  where team_id = (select team_id from shop_ids) and item_code = 'hint'
), 0, 'the hint qty is zero');

-- use shield and radar --------------------------------------------------
create temp table use_shield as
select public.rpc_use_item('shield', null, 'use-shield') as j;

select is((select j ->> 'effect' from use_shield), 'active', 'uses the shield');
select isnt((select j ->> 'shield_until' from use_shield), null,
  'the shield expiry is returned');
select is((
  select qty from public.team_items
  where team_id = (select team_id from shop_ids) and item_code = 'shield'
), 0, 'the shield qty is zero');

select throws_ok(
  format('select public.rpc_use_item(%L, null, %L)', 'shield', 'use-shield-2'),
  'P0001', 'item_not_owned', 'a second shield use is refused'
);

insert into public.positions (team_id, geom, accuracy_m, source, updated_at)
select team_id, extensions.st_point(77.5946, 12.9716)::extensions.geography,
  5, 'test', now()
from shop_ids;

create temp table use_radar as
select public.rpc_use_item('radar', null, 'use-radar') as j;

select is((select j ->> 'effect' from use_radar), 'radar', 'uses the radar');
select ok((
  (select (j ->> 'expires_at')::timestamptz from use_radar)
  between now() + interval '29 seconds' and now() + interval '31 seconds'
), 'the radar is active for 30 seconds');
select is(jsonb_array_length((select j -> 'teams' from use_radar)), 1,
  'the radar returns the positioned teams');
select is((
  select count(*)::int from public.radar_scans
  where team_id = (select team_id from shop_ids) and active
), 1, 'one active radar scan exists');
select is((
  select qty from public.team_items
  where team_id = (select team_id from shop_ids) and item_code = 'radar'
), 1, 'the radar qty survives a use');

select throws_ok(
  format('select public.rpc_use_item(%L, null, %L)', 'radar', 'use-radar-2'),
  'P0001', 'radar_active', 'a second radar use while the scan is live is refused'
);

update public.radar_scans
set active = false
where team_id = (select team_id from shop_ids);

create temp table use_radar_again as
select public.rpc_use_item('radar', null, 'use-radar-3') as j;

select is((select j ->> 'effect' from use_radar_again), 'radar',
  'the radar can be used again after the scan expires');
select is((
  select qty from public.team_items
  where team_id = (select team_id from shop_ids) and item_code = 'radar'
), 1, 'the radar qty stays at one across uses');
select is((
  select count(*)::int from public.radar_scans
  where team_id = (select team_id from shop_ids)
), 1, 'the newest radar scan replaces the expired one');
select is((
  select bool_and(active) from public.radar_scans
  where team_id = (select team_id from shop_ids)
), true, 'the retained radar scan is the active one');

-- validation ------------------------------------------------------------
select throws_ok(
  'select public.rpc_purchase(''hint'', '''')',
  'P0001', 'idempotency_key_required', 'a purchase needs an idempotency key'
);

select throws_ok(
  'select public.rpc_purchase(''nope'', ''buy-nope'')',
  'P0001', 'item_not_found', 'an unknown item is refused'
);

update public.events
set phase = 'frozen'
where id = (select event_id from shop_ids);

select throws_ok(
  format('select public.rpc_purchase(%L, %L)', 'hint', 'buy-frozen'),
  'P0001', 'event_not_live', 'the shop is closed outside live/rush'
);

update public.events
set phase = 'live'
where id = (select event_id from shop_ids);

update public.items
set cost = null
where code = 'radar';

select throws_ok(
  format('select public.rpc_purchase(%L, %L)', 'radar', 'buy-unpriced'),
  'P0001', 'item_not_configured', 'an unpriced item is refused'
);

update public.items
set cost = 30
where code = 'radar';

select throws_ok(
  format('select public.rpc_use_item(%L, %L, %L)', 'hint',
    (select task_no_hint::text from shop_ids), 'use-no-hint'),
  'P0001', 'hint_not_available', 'a task without a hint is refused'
);

select throws_ok(
  format('select public.rpc_use_item(%L, %L, %L)', 'hint',
    '00000000-0000-0000-0000-000000000001', 'use-missing-task'),
  'P0001', 'task_not_found', 'a task outside the event is refused'
);

-- no purchase limit -----------------------------------------------------
insert into public.energy_ledger (team_id, delta, reason)
select team_id, 90, 'test_topup' from shop_ids;

update public.teams
set energy_cached = energy_cached + 90
where id = (select team_id from shop_ids);

create temp table buy_radar_again as
select public.rpc_purchase('radar', 'buy-radar-2') as j;

select is((select (j ->> 'qty')::int from buy_radar_again), 2,
  'the radar has no purchase limit');

select * from finish();
rollback;
