-- 0050 — hex zones clipped to the play area
-- The bbox generator tiled the whole rectangle around the campus, so the map
-- showed hex zones over roads and land outside the play area. Every hex cell
-- that touches the supplied boundary is now clipped to it, so no zone geometry
-- extends outside the play area. The cell keeps its (q, r) id; its center is a
-- point on the clipped surface, which is always inside the zone.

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
  v_count integer;
begin
  v_boundary := extensions.st_transform(p_boundary, 4326);
  v_bounds := extensions.st_envelope(
    extensions.st_transform(p_boundary, 3857)
  );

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
    clipped.geom,
    extensions.st_pointonsurface(clipped.geom)::extensions.geography
  from extensions.st_hexagongrid(p_cell_edge_m, v_bounds) as g
  cross join lateral (
    select part.geom
    from extensions.st_dump(
      extensions.st_collectionextract(
        extensions.st_intersection(
          extensions.st_transform(g.geom, 4326),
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

drop function if exists public.generate_zone_grid_bbox(
  uuid, extensions.geometry, double precision
);
