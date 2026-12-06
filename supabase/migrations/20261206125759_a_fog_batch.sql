-- Fog-of-war responsiveness: record every zone in a position batch, not just
-- the last fix, and return the newly visited zone ids so the client can refresh
-- the map immediately. Before this, a batch that crossed a boundary could skip
-- the intermediate zone until the next report or a manual reload.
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
  v_fix_lat double precision;
  v_fix_lng double precision;
  v_fix_acc real;
  v_fix_heading real;
  v_fix_speed real;
  v_fix_geom extensions.geography;
  v_fix_zone_id uuid;
  v_inserted_zone_id uuid;
  v_visited jsonb := '[]'::jsonb;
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

  for v_fix in
    select value from jsonb_array_elements(p_fixes)
  loop
    begin
      v_fix_lat := (v_fix ->> 'lat')::double precision;
      v_fix_lng := (v_fix ->> 'lng')::double precision;
      v_fix_acc := nullif(v_fix ->> 'accuracy_m', '')::real;
      v_fix_heading := nullif(v_fix ->> 'heading', '')::real;
      v_fix_speed := nullif(v_fix ->> 'speed', '')::real;
    exception when others then
      continue;
    end;

    if v_fix_lat is null or v_fix_lng is null
       or v_fix_lat < -90 or v_fix_lat > 90
       or v_fix_lng < -180 or v_fix_lng > 180 then
      continue;
    end if;

    v_fix_geom := extensions.st_point(v_fix_lng, v_fix_lat)::extensions.geography;

    select z.id into v_fix_zone_id
    from public.zones z
    where z.event_id = v_team.event_id
      and extensions.st_contains(
        z.geom,
        extensions.st_setsrid(
          extensions.st_makepoint(v_fix_lng, v_fix_lat),
          4326
        )
      )
    limit 1;

    if v_fix_zone_id is not null then
      insert into public.zone_visits (team_id, zone_id)
      values (v_team.id, v_fix_zone_id)
      on conflict (team_id, zone_id) do nothing
      returning zone_id into v_inserted_zone_id;

      if v_inserted_zone_id is not null then
        v_visited := v_visited || pg_catalog.to_jsonb(v_inserted_zone_id);
      end if;
    end if;

    -- The final valid fix is the team's current position and drives reveals,
    -- arrivals, and the legacy `zone_id` field.
    v_lat := v_fix_lat;
    v_lng := v_fix_lng;
    v_acc := v_fix_acc;
    v_heading := v_fix_heading;
    v_speed := v_fix_speed;
    v_geom := v_fix_geom;
  end loop;

  if v_lat is null or v_lng is null then
    raise exception 'invalid_fixes' using errcode = 'P0001';
  end if;

  select * into v_zone
  from public.zones z
  where z.event_id = v_team.event_id
    and extensions.st_contains(
      z.geom,
      extensions.st_setsrid(
        extensions.st_makepoint(v_lng, v_lat),
        4326
      )
    )
  limit 1;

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
    'visited_zone_ids', v_visited,
    'unlocked_task_ids', v_unlocked,
    'arrived_task_ids', v_arrived,
    'session_elapsed_seconds', v_elapsed
  );
end;
$$;

revoke all on function public.rpc_report_positions(jsonb) from public;
grant execute on function public.rpc_report_positions(jsonb) to authenticated;
