begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(7);

create temp table hex_fixture on commit drop as
select
  gen_random_uuid() as event_id,
  extensions.st_makeenvelope(
    80.1507363, 12.8385517, 80.1621227, 12.8475158, 4326
  ) as bbox;

insert into public.events (id, name, phase, timezone)
select event_id, 'Hex Grid BBox Test', 'live', 'UTC'
from hex_fixture;

create temp table generated on commit drop as
select public.generate_zone_grid_bbox(
  (select event_id from hex_fixture),
  (select bbox from hex_fixture),
  100
) as n;

select cmp_ok(
  (select n from generated), '>=', 1, 'generates at least one zone'
);

select is((
  select count(*)::int
  from public.zones
  where event_id = (select event_id from hex_fixture)
    and not extensions.st_isvalid(geom)
), 0, 'every generated geom is valid');

select is((
  select count(*)::int
  from public.zones
  where event_id = (select event_id from hex_fixture)
    and extensions.geometrytype(geom) <> 'POLYGON'
), 0, 'every generated geom is a Polygon');

select is((
  select count(*)::int
  from public.zones
  where event_id = (select event_id from hex_fixture)
    and not extensions.st_intersects(
      geom, (select bbox from hex_fixture)
    )
), 0, 'every geom intersects the bbox');

select is((
  select count(distinct label)::int
  from public.zones
  where event_id = (select event_id from hex_fixture)
), (
  select count(*)::int
  from public.zones
  where event_id = (select event_id from hex_fixture)
), 'zone labels are unique');

select is((
  select count(*)::int
  from (
    select distinct q, r
    from public.zones
    where event_id = (select event_id from hex_fixture)
  ) pairs
), (
  select count(*)::int
  from public.zones
  where event_id = (select event_id from hex_fixture)
), '(q,r) pairs are unique');

select ok((
  select extensions.st_contains(geom, center::extensions.geometry)
  from public.zones
  where event_id = (select event_id from hex_fixture)
  order by label
  limit 1
), 'a hex contains its center point');

select * from finish();
rollback;
