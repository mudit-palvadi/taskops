-- Admin team reset, random lootbox placement, and named audit actors.

create or replace function public.rpc_admin_reset_team(
  p_team_id uuid,
  p_starting_energy integer,
  p_confirm text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_team public.teams%rowtype;
  v_released integer := 0;
  v_payload jsonb;
begin
  v_uid := public.assert_admin();

  select * into v_team
  from public.teams
  where id = p_team_id
  for update;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if p_confirm is null or btrim(p_confirm) <> v_team.name then
    raise exception 'confirm_mismatch' using errcode = 'P0001';
  end if;

  if p_starting_energy is null or p_starting_energy < 0 then
    raise exception 'starting_energy_required' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.sabotages
    where imposter_team_id = v_team.id and state = 'active'
  ) then
    raise exception 'sabotage_active' using errcode = 'P0001';
  end if;

  delete from public.finish_claims where team_id = v_team.id;
  delete from public.checkins where team_id = v_team.id;
  delete from public.riddle_intervals
  where session_id in (
    select id from public.riddle_sessions where team_id = v_team.id
  );
  delete from public.riddle_sessions where team_id = v_team.id;
  delete from public.shop_purchases where team_id = v_team.id;
  delete from public.item_uses where team_id = v_team.id;
  delete from public.team_items where team_id = v_team.id;

  with released as (
    delete from public.lootbox_claims
    where team_id = v_team.id
    returning lootbox_id
  )
  update public.lootboxes
  set status = 'available'
  where id in (select lootbox_id from released);
  get diagnostics v_released = row_count;

  delete from public.lootbox_gate_passes where team_id = v_team.id;
  delete from public.radar_scans where team_id = v_team.id;
  delete from public.positions where team_id = v_team.id;
  delete from public.task_reveals where team_id = v_team.id;
  delete from public.zone_visits where team_id = v_team.id;
  delete from public.score_ledger where team_id = v_team.id;
  delete from public.energy_ledger where team_id = v_team.id;

  update public.teams
  set points_cached = 0,
      energy_cached = p_starting_energy,
      is_imposter = false,
      shield_until = null,
      shield_used_at = null,
      shield_used_sabotage_id = null
  where id = v_team.id;

  v_payload := jsonb_build_object(
    'team_id', v_team.id,
    'team_name', v_team.name,
    'points', 0,
    'energy', p_starting_energy,
    'lootboxes_released', v_released
  );

  insert into public.audit_log (actor_uid, action, payload)
  values (v_uid, 'admin.reset_team', v_payload);

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':public',
    jsonb_build_object('kind', 'team.reset', 'team_id', v_team.id)
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object('kind', 'team.reset', 'team_id', v_team.id)
  );

  return v_payload;
end;
$$;

revoke all on function public.rpc_admin_reset_team(uuid, integer, text) from public;
grant execute on function public.rpc_admin_reset_team(uuid, integer, text)
  to authenticated;

-- Random lootbox placement: one box for every 2-3 zones, chosen fresh each
-- spawn. The fixed lootbox_spawns config remains as a fallback.
create or replace function public.spawn_lootboxes(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_spawns jsonb;
  v_ratio jsonb;
  v_entry jsonb;
  v_lat double precision;
  v_lng double precision;
  v_tier text;
  v_geom extensions.geography;
  v_zone_id uuid;
  v_lootbox_id uuid;
  v_ids jsonb := '[]'::jsonb;
  v_count integer := 0;
  v_zone_count integer := 0;
  v_min integer;
  v_max integer;
  v_divisor integer;
  v_target integer;
  v_zone record;
begin
  select value into v_ratio
  from public.game_config
  where event_id = p_event_id and key = 'lootbox_spawn_ratio';

  if v_ratio is not null then
    if jsonb_typeof(v_ratio) <> 'object' then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end if;

    if exists (
      select 1 from public.lootboxes where event_id = p_event_id
    ) then
      return jsonb_build_object(
        'spawned', 0,
        'existing', true,
        'lootbox_ids', '[]'::jsonb
      );
    end if;

    begin
      v_min := coalesce((v_ratio ->> 'min_zones_per_box')::integer, 2);
      v_max := coalesce((v_ratio ->> 'max_zones_per_box')::integer, 3);
    exception when others then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end;

    if v_min < 1 or v_max < v_min then
      raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
    end if;

    select count(*) into v_zone_count
    from public.zones where event_id = p_event_id;

    if v_zone_count = 0 then
      raise exception 'no_zones' using errcode = 'P0001';
    end if;

    v_divisor := v_min
      + floor(pg_catalog.random() * (v_max - v_min + 1))::integer;
    v_target := ceil(v_zone_count::numeric / v_divisor)::integer;

    for v_zone in
      select z.id, z.center
      from public.zones z
      where z.event_id = p_event_id
      order by pg_catalog.random()
      limit v_target
    loop
      v_tier := case when v_count % 5 = 4 then 'rare' else 'common' end;

      insert into public.lootboxes (event_id, zone_id, geom, tier, status)
      values (p_event_id, v_zone.id, v_zone.center, v_tier, 'available')
      returning id into v_lootbox_id;

      v_ids := v_ids || pg_catalog.to_jsonb(v_lootbox_id);
      v_count := v_count + 1;
    end loop;

    return jsonb_build_object(
      'spawned', v_count,
      'existing', false,
      'lootbox_ids', v_ids
    );
  end if;

  select value into v_spawns
  from public.game_config
  where event_id = p_event_id and key = 'lootbox_spawns';

  if v_spawns is null or jsonb_typeof(v_spawns) <> 'array' then
    raise exception 'lootbox_spawns_not_configured' using errcode = 'P0001';
  end if;

  for v_entry in
    select value from jsonb_array_elements(v_spawns)
  loop
    begin
      v_lat := (v_entry ->> 'lat')::double precision;
      v_lng := (v_entry ->> 'lng')::double precision;
    exception when others then
      v_lat := null;
      v_lng := null;
    end;

    v_tier := nullif(btrim(coalesce(v_entry ->> 'tier', '')), '');

    if v_lat is null or v_lng is null or v_tier is null
       or v_lat < -90 or v_lat > 90 or v_lng < -180 or v_lng > 180 then
      continue;
    end if;

    v_geom := extensions.st_setsrid(
      extensions.st_makepoint(v_lng, v_lat),
      4326
    )::extensions.geography;

    select z.id into v_zone_id
    from public.zones z
    where z.event_id = p_event_id
    order by extensions.st_distance(z.center, v_geom)
    limit 1;

    if v_zone_id is null then
      continue;
    end if;

    if exists (
      select 1
      from public.lootboxes l
      where l.event_id = p_event_id
        and extensions.st_dwithin(l.geom, v_geom, 1)
    ) then
      continue;
    end if;

    insert into public.lootboxes (event_id, zone_id, geom, tier, status)
    values (p_event_id, v_zone_id, v_geom, v_tier, 'available')
    returning id into v_lootbox_id;

    v_ids := v_ids || pg_catalog.to_jsonb(v_lootbox_id);
    v_count := v_count + 1;
  end loop;

  return jsonb_build_object(
    'spawned', v_count,
    'existing', false,
    'lootbox_ids', v_ids
  );
end;
$$;

revoke all on function public.spawn_lootboxes(uuid) from public;

-- Name the staff actor in the audit feed. The exit RPC already records the
-- volunteer's auth uid as the actor.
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
      'actor_name', st.display_name,
      'actor_role', st.role,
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
    left join lateral (
      select s.display_name, s.role
      from public.staff s
      where s.auth_uid = a.actor_uid
      limit 1
    ) st on true
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_audit(integer) from public;
grant execute on function public.rpc_admin_audit(integer) to authenticated;
