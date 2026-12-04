-- 0031 - admin live-map and meltdown QR reads
-- These are the server reads for B's admin live map and P-19 site QR print
-- surface. Both are admin-only; positions are a pull, not a fan-out.

create or replace function public.rpc_admin_positions(
  p_event_id uuid,
  p_updated_since timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb;
begin
  perform public.assert_admin();

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'team_id', t.id,
      'name', t.name,
      'color', t.color,
      'is_imposter', t.is_imposter,
      'lat', extensions.st_y(p.geom::extensions.geometry),
      'lng', extensions.st_x(p.geom::extensions.geometry),
      'accuracy_m', p.accuracy_m,
      'heading_deg', p.heading_deg,
      'speed_mps', p.speed_mps,
      'updated_at', p.updated_at
    ) order by t.name
  ), '[]'::jsonb)
  into v_payload
  from public.positions p
  join public.teams t on t.id = p.team_id
  where t.event_id = p_event_id
    and (p_updated_since is null or p.updated_at > p_updated_since);

  return v_payload;
end;
$$;

revoke all on function public.rpc_admin_positions(uuid, timestamptz) from public;
grant execute on function public.rpc_admin_positions(uuid, timestamptz) to authenticated;

create or replace function public.rpc_admin_meltdown(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb;
begin
  perform public.assert_admin();

  select jsonb_build_object(
    'meltdown_id', m.id,
    'sabotage_id', s.id,
    'state', m.state,
    'started_at', m.started_at,
    'expires_at', m.expires_at,
    'penalty_pct', m.penalty_pct,
    'sites', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'site_id', ms.id,
          'label', ms.label,
          'state', ms.state,
          'qr_code', ms.qr_code,
          'lat', extensions.st_y(ms.geom::extensions.geometry),
          'lng', extensions.st_x(ms.geom::extensions.geometry),
          'cleared_by_team_id', ms.cleared_by_team_id,
          'cleared_at', ms.cleared_at
        ) order by ms.label
      )
      from public.meltdown_sites ms
      where ms.meltdown_id = m.id
    ), '[]'::jsonb)
  )
  into v_payload
  from public.meltdowns m
  join public.sabotages s on s.id = m.sabotage_id
  where s.event_id = p_event_id
  order by m.started_at desc
  limit 1;

  return v_payload; -- null when the event has no meltdown
end;
$$;

revoke all on function public.rpc_admin_meltdown(uuid) from public;
grant execute on function public.rpc_admin_meltdown(uuid) to authenticated;
