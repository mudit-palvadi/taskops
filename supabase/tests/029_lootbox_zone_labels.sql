begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(5);

create temp table lz_ids (event_id uuid) on commit drop;

insert into public.events (name, phase, starts_at, timezone)
values ('Lootbox Zone Labels Test', 'live', now() - interval '1 hour', 'UTC');

insert into lz_ids (event_id)
select id from public.events where name = 'Lootbox Zone Labels Test';

select public.generate_zone_grid(event_id, 12.9716, 77.5946, 120, 3)
from lz_ids;

insert into public.game_config (event_id, key, value)
select event_id, 'lootbox_spawn_ratio',
  '{"min_zones_per_box":2,"max_zones_per_box":3}'::jsonb
from lz_ids;

insert into public.game_config (event_id, key, value)
select event_id, 'lootbox_zone_labels',
  '["Z01","Z02","Z03","Z04"]'::jsonb
from lz_ids;

select is((
  select count(*)::int
  from public.zones
  where event_id = (select event_id from lz_ids)
    and label in ('Z01', 'Z02', 'Z03', 'Z04')
), 4, 'the four allowed zones exist');

create temp table lz_spawn as
select public.spawn_lootboxes((select event_id from lz_ids)) as j;

select is((
  select (j ->> 'spawned')::int from lz_spawn
), 2, 'one box per two or three allowed zones');

select is((
  select count(*)::int
  from public.lootboxes l
  join public.zones z on z.id = l.zone_id
  where l.event_id = (select event_id from lz_ids)
    and z.label not in ('Z01', 'Z02', 'Z03', 'Z04')
), 0, 'no box spawns outside the allowed zones');

select is((
  select count(distinct zone_id)::int
  from public.lootboxes
  where event_id = (select event_id from lz_ids)
), (select (j ->> 'spawned')::int from lz_spawn),
  'each box is in a distinct zone');

create temp table lz_spawn2 as
select public.spawn_lootboxes((select event_id from lz_ids)) as j;

select is((select j ->> 'existing' from lz_spawn2), 'true',
  'a repeated spawn keeps the existing boxes');

select * from finish();
rollback;
