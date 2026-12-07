begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(7);

create temp table lr_ids (event_id uuid) on commit drop;

insert into public.events (name, phase, starts_at, timezone)
values ('Lootbox Respawn Start Test', 'lobby', now(), 'UTC');

insert into lr_ids (event_id)
select id from public.events where name = 'Lootbox Respawn Start Test';

insert into public.zones (event_id, q, r, label, geom, center)
select
  event_id,
  n,
  0,
  'Z0' || n,
  extensions.st_buffer(
    extensions.st_setsrid(
      extensions.st_makepoint(80.1540 + n * 0.001, 12.8428),
      4326
    ),
    0.0004
  ),
  extensions.st_setsrid(
    extensions.st_makepoint(80.1540 + n * 0.001, 12.8428),
    4326
  )::extensions.geography
from lr_ids, generate_series(1, 6) as n;

insert into public.game_config (event_id, key, value)
select event_id, 'lootbox_spawn_ratio',
  '{"min_zones_per_box":1,"max_zones_per_box":1}'::jsonb
from lr_ids;

insert into public.game_config (event_id, key, value)
select event_id, 'lootbox_zone_labels',
  '["Z01","Z02","Z03"]'::jsonb
from lr_ids;

insert into public.lootboxes (event_id, zone_id, geom, tier, status)
select
  event_id,
  (select id from public.zones
   where event_id = (select event_id from lr_ids) and label = 'Z06'),
  (select center from public.zones
   where event_id = (select event_id from lr_ids) and label = 'Z06'),
  'common',
  'available'
from lr_ids;

update public.events
set phase = 'live'
where id = (select event_id from lr_ids);

select is((
  select count(*)::int
  from public.lootboxes
  where event_id = (select event_id from lr_ids)
), 3, 'starting respawns one box per eligible zone');

select is((
  select count(*)::int
  from public.lootboxes l
  join public.zones z on z.id = l.zone_id
  where l.event_id = (select event_id from lr_ids)
    and z.label not in ('Z01', 'Z02', 'Z03')
), 0, 'the respawn stays inside the configured zone list');

select is((
  select count(*)::int
  from public.lootboxes
  where event_id = (select event_id from lr_ids)
    and status = 'available'
), 3, 'the respawned boxes are available');

select is((
  select phase::text from public.events
  where id = (select event_id from lr_ids)
), 'live', 'the event still reaches live');

update public.events
set phase = 'paused'
where id = (select event_id from lr_ids);

update public.events
set phase = 'live'
where id = (select event_id from lr_ids);

select is((
  select count(*)::int
  from public.lootboxes
  where event_id = (select event_id from lr_ids)
), 3, 'resuming from pause keeps the current lootbox set');

create temp table lr_plain_ids (event_id uuid) on commit drop;

insert into public.events (name, phase, starts_at, timezone)
values ('Lootbox Respawn No Config Test', 'lobby', now(), 'UTC');

insert into lr_plain_ids (event_id)
select id from public.events where name = 'Lootbox Respawn No Config Test';

insert into public.zones (event_id, q, r, label, geom, center)
select
  event_id,
  1,
  0,
  'Z01',
  extensions.st_buffer(
    extensions.st_setsrid(
      extensions.st_makepoint(80.1541, 12.8428),
      4326
    ),
    0.0004
  ),
  extensions.st_setsrid(
    extensions.st_makepoint(80.1541, 12.8428),
    4326
  )::extensions.geography
from lr_plain_ids;

insert into public.lootboxes (event_id, zone_id, geom, tier, status)
select
  event_id,
  (select id from public.zones where event_id = (select event_id from lr_plain_ids)),
  (select center from public.zones where event_id = (select event_id from lr_plain_ids)),
  'common',
  'available'
from lr_plain_ids;

update public.events
set phase = 'live'
where id = (select event_id from lr_plain_ids);

select is((
  select count(*)::int
  from public.lootboxes
  where event_id = (select event_id from lr_plain_ids)
), 1, 'an event without lootbox config keeps its boxes');

select is((
  select phase::text from public.events
  where id = (select event_id from lr_plain_ids)
), 'live', 'an event without lootbox config still starts');

select * from finish();
rollback;
