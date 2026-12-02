begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(3);

create temp table grid_ids (event_id uuid) on commit drop;
insert into grid_ids default values;

insert into public.events (name, phase, timezone)
values ('Grid Test', 'live', 'UTC')
returning id;

update grid_ids
set event_id = (select id from public.events where name = 'Grid Test');

create temp table generated as
select public.generate_zone_grid(
  (select event_id from grid_ids), 12.9716, 77.5946, 120, 3
) as n;

select cmp_ok(
  (select n from generated), '>=', 10, 'generates hex zones'
);

select is((
  select count(*)::int
  from public.zones
  where event_id = (select event_id from grid_ids)
    and not extensions.st_isvalid(geom)
), 0, 'every zone polygon is valid');

select is((
  select count(distinct label)::int
  from public.zones
  where event_id = (select event_id from grid_ids)
), (
  select count(*)::int
  from public.zones
  where event_id = (select event_id from grid_ids)
), 'zone labels are unique');

select * from finish();
rollback;
