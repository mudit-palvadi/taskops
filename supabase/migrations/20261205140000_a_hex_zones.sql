-- 0033 — bbox hex zone generator for the demo campus
-- Builds a hexagonal grid over a bbox. The demo seed uses the VIT Chennai
-- campus bbox with a 100 m cell edge placeholder. Hexes are stored unclipped:
-- zones.geom is Polygon-only, so clipping at the bbox would create partial
-- cells.

create or replace function public.generate_zone_grid_bbox(
  p_event_id uuid,
  p_bbox extensions.geometry,
  p_cell_edge_m double precision default 100
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bounds extensions.geometry;
  v_count integer;
begin
  v_bounds := extensions.st_transform(p_bbox, 3857);

  insert into public.zones (event_id, q, r, label, geom, center)
  select
    p_event_id,
    g.i::integer,
    g.j::integer,
    pg_catalog.format(
      'Z%s',
      pg_catalog.lpad(
        (row_number() over (order by g.j, g.i))::text,
        2,
        '0'
      )
    ),
    extensions.st_transform(g.geom, 4326),
    extensions.st_transform(
      extensions.st_centroid(g.geom),
      4326
    )::extensions.geography
  from extensions.st_hexagongrid(p_cell_edge_m, v_bounds) as g
  where extensions.st_intersects(g.geom, v_bounds)
  on conflict (event_id, q, r) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.generate_zone_grid_bbox(
  uuid, extensions.geometry, double precision
) from public;
