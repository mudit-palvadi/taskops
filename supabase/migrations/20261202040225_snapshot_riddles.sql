-- 0009 — player snapshot and zone riddles
-- The snapshot is the single restore call: event, team, sessions, zones, tasks,
-- blackouts, meltdown, nearby lootboxes, shop, and leaderboard.

create or replace function public.team_session_elapsed(p_session_id uuid)
returns integer
language sql
security definer
set search_path = ''
stable
as $$
  select coalesce(
    sum(
      extract(epoch from (coalesce(i.ended_at, pg_catalog.now()) - i.started_at))
    ),
    0
  )::integer
  from public.riddle_intervals i
  where i.session_id = p_session_id;
$$;

revoke all on function public.team_session_elapsed(uuid) from public;

create or replace function public.rpc_event_snapshot(p_seq bigint default 0)
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_event public.events%rowtype;
  v_pos public.positions%rowtype;
  v_active jsonb;
  v_paused jsonb;
  v_zones jsonb;
  v_tasks jsonb;
  v_blackouts jsonb;
  v_meltdown jsonb;
  v_lootboxes jsonb;
  v_shop jsonb;
  v_top jsonb;
  v_rank bigint;
  v_seq bigint;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select * into v_event from public.events where id = v_team.event_id;
  select * into v_pos from public.positions where team_id = v_team.id;

  select jsonb_build_object(
    'session_id', s.id,
    'task_id', s.task_id,
    'state', s.state,
    'elapsed_seconds', public.team_session_elapsed(s.id)
  )
  into v_active
  from public.riddle_sessions s
  where s.team_id = v_team.id and s.state = 'active'
  limit 1;

  select coalesce(jsonb_agg(jsonb_build_object(
    'session_id', s.id,
    'task_id', s.task_id,
    'state', s.state,
    'elapsed_seconds', public.team_session_elapsed(s.id)
  ) order by s.entered_at), '[]'::jsonb)
  into v_paused
  from public.riddle_sessions s
  where s.team_id = v_team.id and s.state = 'paused';

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', z.id,
    'q', z.q,
    'r', z.r,
    'label', z.label,
    'state', case
      when exists (
        select 1
        from public.zone_blackouts b
        where b.event_id = v_event.id
          and z.id = any (b.zone_ids)
          and b.starts_at <= pg_catalog.now()
          and b.ends_at > pg_catalog.now()
      ) or (z.blackout_until is not null and z.blackout_until > pg_catalog.now())
      then 'blacked_out'
      else 'normal'
    end,
    'has_unread_riddle', exists (
      select 1
      from public.tasks t
      join public.task_reveals tr
        on tr.task_id = t.id and tr.team_id = v_team.id
      left join public.checkins c
        on c.task_id = t.id and c.team_id = v_team.id
      where t.zone_id = z.id and c.id is null
    ),
    'geom', extensions.st_asgeojson(z.geom)::jsonb
  ) order by z.q, z.r), '[]'::jsonb)
  into v_zones
  from public.zones z
  where z.event_id = v_event.id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', t.id,
    'zone_id', t.zone_id,
    'state', case
      when c.id is not null then 'completed'
      when v_pos.team_id is not null
        and extensions.st_dwithin(t.geom, v_pos.geom, t.arrival_radius_m)
        then 'arrived'
      else 'unlocked'
    end,
    'riddle_md', t.riddle_md,
    'base_points', t.base_points,
    'lat', case
      when c.id is not null
        or (v_pos.team_id is not null
          and extensions.st_dwithin(t.geom, v_pos.geom, t.arrival_radius_m))
      then extensions.st_y(t.geom::extensions.geometry)
      else null
    end,
    'lng', case
      when c.id is not null
        or (v_pos.team_id is not null
          and extensions.st_dwithin(t.geom, v_pos.geom, t.arrival_radius_m))
      then extensions.st_x(t.geom::extensions.geometry)
      else null
    end,
    'gate_required', t.gate_id is not null,
    'gate_passed', tr.gate_passed_at is not null
  ) order by t.created_at), '[]'::jsonb)
  into v_tasks
  from public.tasks t
  join public.task_reveals tr
    on tr.task_id = t.id and tr.team_id = v_team.id
  left join public.checkins c
    on c.task_id = t.id and c.team_id = v_team.id
  where t.event_id = v_event.id
    and (t.hidden_until is null or t.hidden_until <= pg_catalog.now());

  select coalesce(jsonb_agg(jsonb_build_object(
    'zone_ids', b.zone_ids,
    'ends_at', b.ends_at,
    'reason', b.reason
  ) order by b.ends_at), '[]'::jsonb)
  into v_blackouts
  from public.zone_blackouts b
  where b.event_id = v_event.id
    and b.starts_at <= pg_catalog.now()
    and b.ends_at > pg_catalog.now();

  select jsonb_build_object(
    'id', m.id,
    'state', m.state,
    'expires_at', m.expires_at,
    'penalty_pct', m.penalty_pct,
    'sites', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id,
        'label', s.label,
        'state', s.state,
        'lat', extensions.st_y(s.geom::extensions.geometry),
        'lng', extensions.st_x(s.geom::extensions.geometry)
      ) order by s.label)
      from public.meltdown_sites s
      where s.meltdown_id = m.id
    ), '[]'::jsonb)
  )
  into v_meltdown
  from public.meltdowns m
  where m.state = 'active'
  order by m.started_at desc
  limit 1;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', l.id,
    'status', l.status,
    'lat', extensions.st_y(l.geom::extensions.geometry),
    'lng', extensions.st_x(l.geom::extensions.geometry)
  )), '[]'::jsonb)
  into v_lootboxes
  from public.lootboxes l
  where l.event_id = v_event.id
    and l.zone_id = (
      select z.id
      from public.zones z
      where z.event_id = v_event.id
        and z.q = v_pos.zone_q
        and z.r = v_pos.zone_r
      limit 1
    );

  select jsonb_build_object(
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'code', i.code, 'name', i.name, 'cost', i.cost
      ) order by i.code)
      from public.items i
    ), '[]'::jsonb),
    'owned', coalesce((
      select jsonb_agg(jsonb_build_object(
        'code', ti.item_code, 'qty', ti.qty
      ) order by ti.item_code)
      from public.team_items ti
      where ti.team_id = v_team.id
    ), '[]'::jsonb)
  )
  into v_shop;

  with ranked as (
    select
      row_number() over (order by t.points_cached desc, t.name) as rank,
      t.name,
      t.points_cached as points,
      t.id
    from public.teams t
    where t.event_id = v_event.id
  )
  select
    coalesce(jsonb_agg(
      case
        when v_event.phase = 'rush' and r.rank <= 3
          then jsonb_build_object('rank', r.rank, 'name', 'Hidden', 'points', null)
        else jsonb_build_object('rank', r.rank, 'name', r.name, 'points', r.points)
      end
      order by r.rank
    ) filter (where r.rank <= 20), '[]'::jsonb),
    (select r2.rank from ranked r2 where r2.id = v_team.id)
  into v_top, v_rank
  from ranked r;

  select coalesce(max(o.id), 0)
  into v_seq
  from public.broadcast_outbox o
  where o.event_id = v_event.id;

  return jsonb_build_object(
    'seq', v_seq,
    'server_time', pg_catalog.now(),
    'event', jsonb_build_object(
      'id', v_event.id,
      'phase', v_event.phase,
      'starts_at', v_event.starts_at,
      'ends_at', v_event.ends_at
    ),
    'team', jsonb_build_object(
      'team_id', v_team.id,
      'name', v_team.name,
      'color', v_team.color,
      'points', v_team.points_cached,
      'energy', v_team.energy_cached,
      'is_imposter', v_team.is_imposter,
      'shield_until', v_team.shield_until
    ),
    'session', v_active,
    'paused_sessions', v_paused,
    'zones', v_zones,
    'tasks', v_tasks,
    'blackouts', v_blackouts,
    'meltdown', v_meltdown,
    'lootboxes', v_lootboxes,
    'shop', v_shop,
    'leaderboard', jsonb_build_object(
      'top', v_top,
      'self', jsonb_build_object(
        'rank', coalesce(v_rank, 0),
        'points', v_team.points_cached
      )
    )
  );
end;
$$;

revoke all on function public.rpc_event_snapshot(bigint) from public;
grant execute on function public.rpc_event_snapshot(bigint) to authenticated;

create or replace function public.rpc_zone_riddles(p_zone_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_zone public.zones%rowtype;
  v_tasks jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select * into v_zone
  from public.zones
  where id = p_zone_id and event_id = v_team.event_id;

  if not found then
    raise exception 'zone_not_found' using errcode = 'P0001';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', t.id,
    'riddle_md', t.riddle_md,
    'base_points', t.base_points,
    'state', case
      when c.id is not null then 'completed'
      when s.id is not null then 'open'
      else 'unlocked'
    end,
    'gate_required', t.gate_id is not null,
    'gate_passed', tr.gate_passed_at is not null
  ) order by t.created_at), '[]'::jsonb)
  into v_tasks
  from public.tasks t
  join public.task_reveals tr
    on tr.task_id = t.id and tr.team_id = v_team.id
  left join public.checkins c
    on c.task_id = t.id and c.team_id = v_team.id
  left join public.riddle_sessions s
    on s.task_id = t.id
   and s.team_id = v_team.id
   and s.state in ('active', 'paused')
  where t.zone_id = v_zone.id
    and (t.hidden_until is null or t.hidden_until <= pg_catalog.now());

  return jsonb_build_object(
    'zone_id', v_zone.id,
    'label', v_zone.label,
    'tasks', v_tasks
  );
end;
$$;

revoke all on function public.rpc_zone_riddles(uuid) from public;
grant execute on function public.rpc_zone_riddles(uuid) to authenticated;
