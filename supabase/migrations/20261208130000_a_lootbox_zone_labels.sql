-- 0053 — stable zone labels and lootbox spawn zones
-- The clipped grid renumbered zones from Z01, which broke the campus-grid
-- names the admins use. Cells now keep the label of their full-grid row: the
-- grid frame is the event's campus bbox, then cells are clipped to the play
-- boundary. A `lootbox_zone_labels` config list restricts random spawns to the
-- named zones.

create or replace function public.generate_zone_grid_polygon(
  p_event_id uuid,
  p_boundary extensions.geometry,
  p_cell_edge_m double precision default 100
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_boundary extensions.geometry;
  v_bounds extensions.geometry;
  v_campus extensions.geometry;
  v_count integer;
begin
  select e.campus_bbox into v_campus
  from public.events e
  where e.id = p_event_id;

  v_boundary := extensions.st_transform(p_boundary, 4326);
  v_bounds := extensions.st_transform(
    coalesce(v_campus, extensions.st_envelope(p_boundary)),
    3857
  );

  insert into public.zones (event_id, q, r, label, geom, center)
  select
    p_event_id,
    c.i::integer,
    c.j::integer,
    pg_catalog.format(
      'Z%s',
      pg_catalog.lpad(c.n::text, 2, '0')
    ),
    clipped.geom,
    extensions.st_pointonsurface(clipped.geom)::extensions.geography
  from (
    select g.i, g.j, g.geom,
           row_number() over (order by g.j, g.i) as n
    from extensions.st_hexagongrid(p_cell_edge_m, v_bounds) as g
  ) as c
  cross join lateral (
    select part.geom
    from extensions.st_dump(
      extensions.st_collectionextract(
        extensions.st_intersection(
          extensions.st_transform(c.geom, 4326),
          v_boundary
        ),
        3
      )
    ) as part
    order by extensions.st_area(part.geom) desc
    limit 1
  ) as clipped
  on conflict (event_id, q, r) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.generate_zone_grid_polygon(
  uuid, extensions.geometry, double precision
) from public;

-- Spawn lootboxes at zone centers. `lootbox_zone_labels` (a JSON array of
-- labels) limits both the random ratio spawn and the fixed-coordinate fallback
-- to those zones; without the config every zone is eligible.
create or replace function public.spawn_lootboxes(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_spawns jsonb;
  v_ratio jsonb;
  v_zone_labels jsonb;
  v_labels text[];
  v_entry jsonb;
  v_lat double precision;
  v_lng double precision;
  v_tier text;
  v_geom extensions.geography;
  v_zone_id uuid;
  v_lootbox_id uuid;
  v_ids jsonb := '[]'::jsonb;
  v_count integer := 0;
  v_zone_count integer := 0;
  v_min integer;
  v_max integer;
  v_divisor integer;
  v_target integer;
  v_zone record;
begin
  select value into v_zone_labels
  from public.game_config
  where event_id = p_event_id and key = 'lootbox_zone_labels';

  if v_zone_labels is not null then
    if jsonb_typeof(v_zone_labels) <> 'array' then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end if;

    select pg_catalog.array_agg(value) into v_labels
    from pg_catalog.jsonb_array_elements_text(v_zone_labels);
  end if;

  select value into v_ratio
  from public.game_config
  where event_id = p_event_id and key = 'lootbox_spawn_ratio';

  if v_ratio is not null then
    if jsonb_typeof(v_ratio) <> 'object' then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end if;

    if exists (
      select 1 from public.lootboxes where event_id = p_event_id
    ) then
      return jsonb_build_object(
        'spawned', 0,
        'existing', true,
        'lootbox_ids', '[]'::jsonb
      );
    end if;

    begin
      v_min := coalesce((v_ratio ->> 'min_zones_per_box')::integer, 2);
      v_max := coalesce((v_ratio ->> 'max_zones_per_box')::integer, 3);
    exception when others then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end;

    if v_min < 1 or v_max < v_min then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end if;

    select count(*) into v_zone_count
    from public.zones z
    where z.event_id = p_event_id
      and (v_labels is null or z.label = any (v_labels));

    if v_zone_count = 0 then
      raise exception 'no_zones' using errcode = 'P0001';
    end if;

    v_divisor := v_min
      + floor(pg_catalog.random() * (v_max - v_min + 1))::integer;
    v_target := ceil(v_zone_count::numeric / v_divisor)::integer;

    for v_zone in
      select z.id, z.center
      from public.zones z
      where z.event_id = p_event_id
        and (v_labels is null or z.label = any (v_labels))
      order by pg_catalog.random()
      limit v_target
    loop
      v_tier := case when v_count % 5 = 4 then 'rare' else 'common' end;

      insert into public.lootboxes (event_id, zone_id, geom, tier, status)
      values (p_event_id, v_zone.id, v_zone.center, v_tier, 'available')
      returning id into v_lootbox_id;

      v_ids := v_ids || pg_catalog.to_jsonb(v_lootbox_id);
      v_count := v_count + 1;
    end loop;

    return jsonb_build_object(
      'spawned', v_count,
      'existing', false,
      'lootbox_ids', v_ids
    );
  end if;

  select value into v_spawns
  from public.game_config
  where event_id = p_event_id and key = 'lootbox_spawns';

  if v_spawns is null or jsonb_typeof(v_spawns) <> 'array' then
    raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
  end if;

  for v_entry in
    select value from jsonb_array_elements(v_spawns)
  loop
    begin
      v_lat := (v_entry ->> 'lat')::double precision;
      v_lng := (v_entry ->> 'lng')::double precision;
    exception when others then
      v_lat := null;
      v_lng := null;
    end;

    v_tier := nullif(btrim(coalesce(v_entry ->> 'tier', '')), '');

    if v_lat is null or v_lng is null or v_tier is null
       or v_lat < -90 or v_lat > 90 or v_lng < -180 or v_lng > 180 then
      continue;
    end if;

    v_geom := extensions.st_setsrid(
      extensions.st_makepoint(v_lng, v_lat),
      4326
    )::extensions.geography;

    select z.id into v_zone_id
    from public.zones z
    where z.event_id = p_event_id
      and (v_labels is null or z.label = any (v_labels))
    order by extensions.st_distance(z.center, v_geom)
    limit 1;

    if v_zone_id is null then
      continue;
    end if;

    if exists (
      select 1
      from public.lootboxes l
      where l.event_id = p_event_id
        and extensions.st_dwithin(l.geom, v_geom, 1)
    ) then
      continue;
    end if;

    insert into public.lootboxes (event_id, zone_id, geom, tier, status)
    values (p_event_id, v_zone_id, v_geom, v_tier, 'available')
    returning id into v_lootbox_id;

    v_ids := v_ids || pg_catalog.to_jsonb(v_lootbox_id);
    v_count := v_count + 1;
  end loop;

  return jsonb_build_object(
    'spawned', v_count,
    'existing', false,
    'lootbox_ids', v_ids
  );
end;
$$;

revoke all on function public.spawn_lootboxes(uuid) from public;
