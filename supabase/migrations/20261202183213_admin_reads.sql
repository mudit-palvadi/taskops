-- 0019 — admin read surface
-- Read-only admin lists for the console: events, teams, check-ins, audit, standings.

create or replace function public.rpc_admin_events()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin();

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', e.id,
      'name', e.name,
      'phase', e.phase,
      'starts_at', e.starts_at,
      'ends_at', e.ends_at,
      'timezone', e.timezone,
      'campus_bbox', extensions.st_asgeojson(e.campus_bbox)::jsonb
    ) order by e.created_at desc)
    from public.events e
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_events() from public;
grant execute on function public.rpc_admin_events() to authenticated;

create or replace function public.rpc_admin_teams(p_event_id uuid)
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

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', t.id,
      'event_id', t.event_id,
      'name', t.name,
      'color', t.color,
      'points', t.points_cached,
      'energy', t.energy_cached,
      'is_imposter', t.is_imposter,
      'shield_until', t.shield_until,
      'login_name', t.login_name,
      'created_at', t.created_at
    ) order by t.name)
    from public.teams t
    where t.event_id = p_event_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_teams(uuid) from public;
grant execute on function public.rpc_admin_teams(uuid) to authenticated;

create or replace function public.rpc_admin_checkins(p_event_id uuid)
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

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id,
      'team_id', c.team_id,
      'team_name', t.name,
      'task_id', c.task_id,
      'riddle_md', tk.riddle_md,
      'station_id', c.station_id,
      'station_name', s.name,
      'elapsed_seconds', c.elapsed_seconds,
      'quality', c.quality,
      'volunteer_points', c.volunteer_points,
      'base_awarded', c.base_awarded,
      'time_mult', c.time_mult,
      'rush_mult', c.rush_mult,
      'total', round(
        c.base_awarded * c.time_mult * c.rush_mult
      )::integer + c.volunteer_points,
      'created_at', c.created_at,
      'voided', exists (
        select 1
        from public.score_ledger l
        where l.ref_table = 'checkins'
          and l.ref_id = c.id
          and l.reason = 'admin_void'
      )
    ) order by c.created_at desc)
    from (
      select *
      from public.checkins
      where event_id = p_event_id
      order by created_at desc
      limit 200
    ) c
    join public.teams t on t.id = c.team_id
    join public.tasks tk on tk.id = c.task_id
    join public.stations s on s.id = c.station_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_checkins(uuid) from public;
grant execute on function public.rpc_admin_checkins(uuid) to authenticated;

create or replace function public.rpc_admin_standings(p_event_id uuid)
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

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'rank', r.rank,
      'team_id', r.id,
      'name', r.name,
      'color', r.color,
      'points', r.points_cached,
      'energy', r.energy_cached,
      'is_imposter', r.is_imposter
    ) order by r.rank)
    from (
      select
        t.id,
        t.name,
        t.color,
        t.points_cached,
        t.energy_cached,
        t.is_imposter,
        row_number() over (
          order by t.points_cached desc, t.name
        ) as rank
      from public.teams t
      where t.event_id = p_event_id
    ) r
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_standings(uuid) from public;
grant execute on function public.rpc_admin_standings(uuid) to authenticated;

create or replace function public.rpc_admin_audit(
  p_limit integer default 100
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin();

  if p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'invalid_limit' using errcode = 'P0001';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', a.id,
      'actor_uid', a.actor_uid,
      'action', a.action,
      'payload', a.payload,
      'created_at', a.created_at
    ) order by a.id desc)
    from (
      select *
      from public.audit_log
      order by id desc
      limit p_limit
    ) a
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_audit(integer) from public;
grant execute on function public.rpc_admin_audit(integer) to authenticated;
