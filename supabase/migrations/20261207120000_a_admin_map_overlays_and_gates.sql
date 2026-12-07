-- 0049 - full admin map reads and gate assignment
-- Product rules supplied 2026-12-07:
--   * every lootbox has a gate
--   * every riddle has a 70% chance to have a gate
-- The gate id is only a marker: the player derives the mini-game from the
-- target id, so a random uuid is enough. Defaults cover new spawns; the
-- backfill applies the rule once to content created before this migration.

alter table public.lootboxes
  alter column gate_id set default gen_random_uuid()::text;

alter table public.tasks
  alter column gate_id set default case
    when pg_catalog.random() < 0.7 then gen_random_uuid()::text
    else null
  end;

update public.lootboxes
set gate_id = gen_random_uuid()::text
where gate_id is null;

update public.tasks
set gate_id = gen_random_uuid()::text
where gate_id is null
  and pg_catalog.random() < 0.7;

-- Everything the admin live map draws in one round trip: zone outlines,
-- exact riddle points, stations, and every lootbox with its current state.
create or replace function public.rpc_admin_map_features(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin();

  if not exists (select 1 from public.events where id = p_event_id) then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  return jsonb_build_object(
    'zones', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', z.id,
        'label', z.label,
        'q', z.q,
        'r', z.r,
        'blackout_until', z.blackout_until,
        'geometry', extensions.st_asgeojson(z.geom)::jsonb
      ) order by z.label)
      from public.zones z
      where z.event_id = p_event_id
    ), '[]'::jsonb),
    'tasks', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', t.id,
        'zone_id', t.zone_id,
        'zone_label', z.label,
        'station_id', t.station_id,
        'station_name', s.name,
        'riddle_md', t.riddle_md,
        'gate_required', t.gate_id is not null,
        'lat', extensions.st_y(t.geom::extensions.geometry),
        'lng', extensions.st_x(t.geom::extensions.geometry)
      ) order by t.created_at)
      from public.tasks t
      join public.zones z on z.id = t.zone_id
      left join public.stations s on s.id = t.station_id
      where t.event_id = p_event_id
    ), '[]'::jsonb),
    'stations', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'lat', extensions.st_y(s.geom::extensions.geometry),
        'lng', extensions.st_x(s.geom::extensions.geometry),
        'volunteer_count', (
          select count(*)::integer
          from public.staff st
          where st.station_id = s.id
            and st.role = 'volunteer'
            and st.active
        )
      ) order by s.name)
      from public.stations s
      where s.event_id = p_event_id
    ), '[]'::jsonb),
    'lootboxes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', l.id,
        'zone_id', l.zone_id,
        'zone_label', z.label,
        'tier', l.tier,
        'status', l.status,
        'gate_required', l.gate_id is not null,
        'lat', extensions.st_y(l.geom::extensions.geometry),
        'lng', extensions.st_x(l.geom::extensions.geometry),
        'claimed_by', claimed_team.name,
        'claimed_at', claim.claimed_at
      ) order by z.label, l.id)
      from public.lootboxes l
      join public.zones z on z.id = l.zone_id
      left join public.lootbox_claims claim on claim.lootbox_id = l.id
      left join public.teams claimed_team on claimed_team.id = claim.team_id
      where l.event_id = p_event_id
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.rpc_admin_map_features(uuid) from public;
revoke all on function public.rpc_admin_map_features(uuid) from anon;
grant execute on function public.rpc_admin_map_features(uuid) to authenticated;
