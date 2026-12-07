-- The admin live map must show the same blackout the player sees. A zone can
-- be blacked out by the legacy zones.blackout_until stamp or by a rotation or
-- sabotage row in zone_blackouts. Read both and return the active end.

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
        'blackout_until', case
          when active_blackout.ends_at > pg_catalog.now()
            then active_blackout.ends_at
          when z.blackout_until > pg_catalog.now()
            then z.blackout_until
          else null
        end,
        'geometry', extensions.st_asgeojson(z.geom)::jsonb
      ) order by z.label)
      from public.zones z
      left join lateral (
        select max(b.ends_at) as ends_at
        from public.zone_blackouts b
        where b.event_id = p_event_id
          and z.id = any (b.zone_ids)
          and b.starts_at <= pg_catalog.now()
          and b.ends_at > pg_catalog.now()
      ) active_blackout on true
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
