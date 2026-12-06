-- 0037 - fog-of-war zone exploration.
-- A zone becomes explored when the team's position resolves into it. The
-- snapshot hides riddle hints and marks unexplored zones until then.
create table public.zone_visits (
  team_id uuid not null references public.teams (id) on delete cascade,
  zone_id uuid not null references public.zones (id) on delete cascade,
  first_visited_at timestamptz not null default now(),
  primary key (team_id, zone_id)
);

alter table public.zone_visits enable row level security;

-- Backfill the team's current zone from the latest position, if any.
insert into public.zone_visits (team_id, zone_id, first_visited_at)
select p.team_id, z.id, p.updated_at
from public.positions p
join public.teams t on t.id = p.team_id
join public.zones z
  on z.event_id = t.event_id
 and z.q = p.zone_q
 and z.r = p.zone_r
where p.zone_q is not null
  and p.zone_r is not null
on conflict (team_id, zone_id) do nothing;
create or replace function public.rpc_report_positions(p_fixes jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_fix jsonb;
  v_lat double precision;
  v_lng double precision;
  v_acc real;
  v_heading real;
  v_speed real;
  v_geom extensions.geography;
  v_zone public.zones%rowtype;
  v_unlocked jsonb;
  v_arrived jsonb;
  v_elapsed integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if p_fixes is null
     or jsonb_typeof(p_fixes) <> 'array'
     or jsonb_array_length(p_fixes) = 0 then
    raise exception 'invalid_fixes' using errcode = 'P0001';
  end if;

  v_fix := p_fixes -> (jsonb_array_length(p_fixes) - 1);
  v_lat := (v_fix ->> 'lat')::double precision;
  v_lng := (v_fix ->> 'lng')::double precision;
  v_acc := nullif(v_fix ->> 'accuracy_m', '')::real;
  v_heading := nullif(v_fix ->> 'heading', '')::real;
  v_speed := nullif(v_fix ->> 'speed', '')::real;

  if v_lat is null or v_lng is null
     or v_lat < -90 or v_lat > 90
     or v_lng < -180 or v_lng > 180 then
    raise exception 'invalid_fixes' using errcode = 'P0001';
  end if;

  v_geom := extensions.st_point(v_lng, v_lat)::extensions.geography;

  select * into v_zone
  from public.zones z
  where z.event_id = v_team.event_id
    and extensions.st_contains(
      z.geom,
      extensions.st_setsrid(extensions.st_makepoint(v_lng, v_lat), 4326)
    )
  limit 1;

  if v_zone.id is not null then
    insert into public.zone_visits (team_id, zone_id)
    values (v_team.id, v_zone.id)
    on conflict (team_id, zone_id) do nothing;
  end if;

  insert into public.positions as p (
    team_id, geom, accuracy_m, heading_deg, speed_mps,
    zone_q, zone_r, source, updated_at, seq
  ) values (
    v_team.id, v_geom, v_acc, v_heading, v_speed,
    v_zone.q, v_zone.r, 'gps', pg_catalog.now(), 1
  )
  on conflict (team_id) do update set
    geom = excluded.geom,
    accuracy_m = excluded.accuracy_m,
    heading_deg = excluded.heading_deg,
    speed_mps = excluded.speed_mps,
    zone_q = excluded.zone_q,
    zone_r = excluded.zone_r,
    source = excluded.source,
    updated_at = excluded.updated_at,
    seq = p.seq + 1;

  with inserted as (
    insert into public.task_reveals (team_id, task_id)
    select v_team.id, t.id
    from public.tasks t
    where t.event_id = v_team.event_id
      and t.zone_id = v_zone.id
      and (t.hidden_until is null or t.hidden_until <= pg_catalog.now())
    on conflict (team_id, task_id) do nothing
    returning task_id
  )
  select coalesce(jsonb_agg(task_id), '[]'::jsonb)
  into v_unlocked
  from inserted;

  select coalesce(jsonb_agg(t.id), '[]'::jsonb)
  into v_arrived
  from public.tasks t
  join public.task_reveals tr
    on tr.task_id = t.id and tr.team_id = v_team.id
  left join public.checkins c
    on c.task_id = t.id and c.team_id = v_team.id
  where t.event_id = v_team.event_id
    and c.id is null
    and extensions.st_dwithin(t.geom, v_geom, t.arrival_radius_m);

  select public.team_session_elapsed(s.id)
  into v_elapsed
  from public.riddle_sessions s
  where s.team_id = v_team.id and s.state = 'active'
  limit 1;

  return jsonb_build_object(
    'accepted', 1,
    'zone_id', v_zone.id,
    'unlocked_task_ids', v_unlocked,
    'arrived_task_ids', v_arrived,
    'session_elapsed_seconds', v_elapsed
  );
end;
$$;

revoke all on function public.rpc_report_positions(jsonb) from public;
grant execute on function public.rpc_report_positions(jsonb) to authenticated;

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
  v_claim_radius numeric;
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
    'explored', vv.team_id is not null,
    'has_unread_riddle', case
      when vv.team_id is null then false
      else exists (
        select 1
        from public.tasks t
        join public.task_reveals tr
          on tr.task_id = t.id and tr.team_id = v_team.id
        left join public.checkins c
          on c.task_id = t.id and c.team_id = v_team.id
        where t.zone_id = z.id and c.id is null
      )
    end,
    'geom', extensions.st_asgeojson(z.geom)::jsonb
  ) order by z.q, z.r), '[]'::jsonb)
  into v_zones
  from public.zones z
  left join public.zone_visits vv
    on vv.team_id = v_team.id and vv.zone_id = z.id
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
  join public.sabotages s on s.id = m.sabotage_id
  where m.state = 'active'
    and s.event_id = v_event.id
  order by m.started_at desc
  limit 1;

  select (value #>> '{}')::numeric into v_claim_radius
  from public.game_config
  where event_id = v_event.id and key = 'lootbox_claim_radius_m';

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', l.id,
    'status', l.status,
    'tier', l.tier,
    'lat', extensions.st_y(l.geom::extensions.geometry),
    'lng', extensions.st_x(l.geom::extensions.geometry),
    'distance_m', case
      when v_pos.team_id is null then null
      else round(extensions.st_distance(l.geom, v_pos.geom)::numeric, 1)
    end,
    'claim_radius_m', coalesce(v_claim_radius, 0),
    'in_range', v_pos.team_id is not null
      and v_claim_radius is not null
      and extensions.st_distance(l.geom, v_pos.geom) <= v_claim_radius,
    'gate_required', l.gate_id is not null,
    'gate_passed', exists (
      select 1
      from public.lootbox_gate_passes gp
      where gp.lootbox_id = l.id
        and gp.team_id = v_team.id
    ),
    'claimed_by_team_id', c.team_id,
    'claimed_by_name', ct.name,
    'claimed_at', c.claimed_at
  ) order by l.created_at), '[]'::jsonb)
  into v_lootboxes
  from public.lootboxes l
  left join public.lootbox_claims c on c.lootbox_id = l.id
  left join public.teams ct on ct.id = c.team_id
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
        'code', i.code, 'name', i.name, 'cost', i.cost,
        'purchase_limit', i.purchase_limit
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
      'shield_until', v_team.shield_until,
      'sabotage', (
        select jsonb_build_object(
          'id', s.id,
          'kind', s.kind,
          'state', s.state,
          'ends_at', s.ends_at
        )
        from public.sabotages s
        where s.imposter_team_id = v_team.id
          and s.state <> 'cancelled'
        order by s.started_at desc
        limit 1
      )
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

