begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(7);

create temp table lr_ids (
  event_id uuid,
  zone_count integer
) on commit drop;

insert into public.events (name, phase, starts_at, timezone)
values ('Lootbox Random Test', 'live', now() - interval '1 hour', 'UTC');

insert into lr_ids (event_id)
select id from public.events where name = 'Lootbox Random Test';

select public.generate_zone_grid(event_id, 12.9716, 77.5946, 120, 3) from lr_ids;

update lr_ids
set zone_count = (
  select count(*)::int from public.zones
  where event_id = (select event_id from lr_ids)
);

insert into public.game_config (event_id, key, value)
select event_id, 'lootbox_spawn_ratio',
  '{"min_zones_per_box":2,"max_zones_per_box":3}'::jsonb
from lr_ids;

create temp table spawn1 as
select public.spawn_lootboxes((select event_id from lr_ids)) as j;

select ok((
  select (j ->> 'spawned')::int
  from spawn1
) between ceil((select zone_count from lr_ids)::numeric / 3)::int
      and ceil((select zone_count from lr_ids)::numeric / 2)::int,
  'one box per two or three zones');

select is((
  select count(*)::int from public.lootboxes
  where event_id = (select event_id from lr_ids)
), (select (j ->> 'spawned')::int from spawn1), 'the spawned count matches');

select is((
  select count(distinct zone_id)::int from public.lootboxes
  where event_id = (select event_id from lr_ids)
), (select (j ->> 'spawned')::int from spawn1), 'each box is in a distinct zone');

select is((
  select count(*)::int from public.lootboxes
  where event_id = (select event_id from lr_ids) and tier = 'rare'
), (select (j ->> 'spawned')::int / 5 from spawn1), 'every fifth box is rare');

create temp table spawn2 as
select public.spawn_lootboxes((select event_id from lr_ids)) as j;

select is((select j ->> 'existing' from spawn2), 'true',
  'a repeated spawn keeps the existing boxes');
select is((
  select count(*)::int from public.lootboxes
  where event_id = (select event_id from lr_ids)
), (select (j ->> 'spawned')::int from spawn1), 'a repeated spawn adds none');

select is((
  select count(*)::int from public.lootboxes
  where event_id = (select event_id from lr_ids) and status = 'available'
), (select (j ->> 'spawned')::int from spawn1), 'all spawned boxes are available');

select * from finish();
rollback;
