-- 0017 — hex zone grid for a placeholder campus
-- Generates hex zones around a center. Grid size and campus are still open;
-- the demo seed uses placeholder values.

create or replace function public.generate_zone_grid(
  p_event_id uuid,
  p_center_lat double precision,
  p_center_lng double precision,
  p_cell_size_m double precision default 120,
  p_radius_cells integer default 3
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_center extensions.geometry;
  v_bounds extensions.geometry;
  v_count integer;
begin
  v_center := extensions.st_transform(
    extensions.st_setsrid(
      extensions.st_makepoint(p_center_lng, p_center_lat),
      4326
    ),
    3857
  );

  v_bounds := extensions.st_expand(
    extensions.st_makeenvelope(
      extensions.st_x(v_center) - p_radius_cells * p_cell_size_m * 1.5,
      extensions.st_y(v_center) - p_radius_cells * p_cell_size_m,
      extensions.st_x(v_center) + p_radius_cells * p_cell_size_m * 1.5,
      extensions.st_y(v_center) + p_radius_cells * p_cell_size_m,
      3857
    ),
    p_cell_size_m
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
    extensions.st_transform(g.geom, 4326),
    extensions.st_transform(
      extensions.st_centroid(g.geom),
      4326
    )::extensions.geography
  from extensions.st_hexagongrid(p_cell_size_m, v_bounds) as g
  where extensions.st_distance(
    extensions.st_centroid(g.geom),
    v_center
  ) <= p_radius_cells * p_cell_size_m
  on conflict (event_id, q, r) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.generate_zone_grid(
  uuid, double precision, double precision, double precision, integer
) from public;
