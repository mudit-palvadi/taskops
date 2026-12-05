-- 0034 — lootboxes: gates, spawning, claiming, and snapshot fields
-- The demo claim radius, spawn points, and drop weights are placeholders; the
-- real values stay open in PRD §8. A claim is one row per lootbox, so the
-- primary key and the row lock on the lootbox are the concurrency guard.
-- Retries are guarded by (team_id, idempotency_key).

alter table public.lootboxes
  add column gate_id text;

alter table public.lootbox_claims
  add column idempotency_key text;

create unique index lootbox_claims_team_idempotency_key
  on public.lootbox_claims (team_id, idempotency_key)
  where idempotency_key is not null;

create table public.lootbox_gate_passes (
  lootbox_id uuid not null references public.lootboxes (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  passed_at timestamptz not null default now(),
  primary key (lootbox_id, team_id)
);

alter table public.lootbox_gate_passes enable row level security;

-- Spawns the configured demo points. The within-1 m check makes a repeated
-- seed/admin call a no-op; an existing lootbox is never moved or reset.
create or replace function public.spawn_lootboxes(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_spawns jsonb;
  v_entry jsonb;
  v_lat double precision;
  v_lng double precision;
  v_tier text;
  v_geom extensions.geography;
  v_zone_id uuid;
  v_lootbox_id uuid;
  v_ids jsonb := '[]'::jsonb;
  v_count integer := 0;
begin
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
    'lootbox_ids', v_ids
  );
end;
$$;

revoke all on function public.spawn_lootboxes(uuid) from public;

create or replace function public.rpc_admin_spawn_lootboxes(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_event public.events%rowtype;
  v_result jsonb;
begin
  v_uid := public.assert_admin();

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  v_result := public.spawn_lootboxes(p_event_id);

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.spawn_lootboxes',
    jsonb_build_object(
      'event_id', p_event_id,
      'spawned', v_result -> 'spawned',
      'lootbox_ids', v_result -> 'lootbox_ids'
    )
  );

  return v_result || jsonb_build_object('event_id', p_event_id);
end;
$$;

revoke all on function public.rpc_admin_spawn_lootboxes(uuid) from public;
grant execute on function public.rpc_admin_spawn_lootboxes(uuid) to authenticated;

-- Mirrors rpc_gate_passed: the mini-game result is client-side, this records
-- the server-side unlock. The pass is per lootbox and team.
create or replace function public.rpc_lootbox_gate_passed(
  p_lootbox_id uuid,
  p_elapsed_s integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_lootbox public.lootboxes%rowtype;
  v_pos public.positions%rowtype;
  v_radius numeric;
  v_passed timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  if p_elapsed_s is null or p_elapsed_s < 0 then
    raise exception 'invalid_elapsed' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select * into v_lootbox
  from public.lootboxes
  where id = p_lootbox_id
    and event_id = v_team.event_id;

  if not found then
    raise exception 'lootbox_not_found' using errcode = 'P0001';
  end if;

  if v_lootbox.gate_id is null then
    raise exception 'gate_not_required' using errcode = 'P0001';
  end if;

  select * into v_pos from public.positions where team_id = v_team.id;
  if not found then
    raise exception 'arrival_required' using errcode = 'P0001';
  end if;

  select (value #>> '{}')::numeric into v_radius
  from public.game_config
  where event_id = v_team.event_id and key = 'lootbox_claim_radius_m';

  if v_radius is null or v_radius <= 0 then
    raise exception 'config_not_configured' using errcode = 'P0001';
  end if;

  if extensions.st_distance(v_lootbox.geom, v_pos.geom) > v_radius then
    raise exception 'lootbox_too_far' using errcode = 'P0001';
  end if;

  insert into public.lootbox_gate_passes (lootbox_id, team_id)
  values (v_lootbox.id, v_team.id)
  on conflict (lootbox_id, team_id) do nothing;

  select gp.passed_at into v_passed
  from public.lootbox_gate_passes gp
  where gp.lootbox_id = v_lootbox.id
    and gp.team_id = v_team.id;

  return jsonb_build_object(
    'lootbox_id', v_lootbox.id,
    'gate_passed_at', v_passed
  );
end;
$$;

revoke all on function public.rpc_lootbox_gate_passed(uuid, integer) from public;
grant execute on function public.rpc_lootbox_gate_passed(uuid, integer) to authenticated;

-- Opens one lootbox. Lootbox state checks return {error} JSON so a failed
-- attempt is not retried forever by a client; auth/team/phase checks raise,
-- matching the other player RPCs.
create or replace function public.rpc_open_lootbox(
  p_lootbox_id uuid,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_event public.events%rowtype;
  v_pos public.positions%rowtype;
  v_lootbox public.lootboxes%rowtype;
  v_claim public.lootbox_claims%rowtype;
  v_radius numeric;
  v_distance numeric;
  v_table jsonb;
  v_entry jsonb;
  v_weight numeric;
  v_total_weight numeric := 0;
  v_roll numeric;
  v_cursor numeric := 0;
  v_kind text;
  v_amount integer;
  v_last_kind text;
  v_last_amount integer;
  v_unlock integer;
  v_imposter_allowed boolean;
  v_table_is_default boolean := false;
  v_claimed_at timestamptz;
  v_energy integer;
  v_points integer;
  v_is_imposter boolean;
  v_key text := btrim(coalesce(p_idempotency_key, ''));
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select * into v_event from public.events where id = v_team.event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_key = '' then
    raise exception 'idempotency_key_required' using errcode = 'P0001';
  end if;

  -- Replay first, so a dropped response stays harmless even if the phase
  -- changed in between.
  select * into v_claim
  from public.lootbox_claims
  where team_id = v_team.id
    and idempotency_key = v_key
  limit 1;

  if found then
    select points_cached, energy_cached, is_imposter
    into v_points, v_energy, v_is_imposter
    from public.teams
    where id = v_team.id;

    return jsonb_build_object(
      'lootbox_id', v_claim.lootbox_id,
      'reward', jsonb_build_object(
        'kind', v_claim.reward_kind,
        'amount', v_claim.reward_amount
      ),
      'energy', v_energy,
      'points', v_points,
      'is_imposter', v_is_imposter,
      'claimed_at', v_claim.claimed_at
    );
  end if;

  if v_event.phase not in ('live', 'rush') then
    raise exception 'event_not_live' using errcode = 'P0001';
  end if;

  select * into v_lootbox
  from public.lootboxes
  where id = p_lootbox_id
    and event_id = v_team.event_id
  for update;

  if not found or v_lootbox.status = 'dormant' then
    return jsonb_build_object('error', 'lootbox_unavailable');
  end if;

  select * into v_claim
  from public.lootbox_claims
  where lootbox_id = v_lootbox.id;

  if found then
    if v_claim.team_id = v_team.id then
      select points_cached, energy_cached, is_imposter
      into v_points, v_energy, v_is_imposter
      from public.teams
      where id = v_team.id;

      return jsonb_build_object(
        'lootbox_id', v_claim.lootbox_id,
        'reward', jsonb_build_object(
          'kind', v_claim.reward_kind,
          'amount', v_claim.reward_amount
        ),
        'energy', v_energy,
        'points', v_points,
        'is_imposter', v_is_imposter,
        'claimed_at', v_claim.claimed_at
      );
    end if;

    raise exception 'already_looted' using errcode = 'P0001';
  end if;

  if v_lootbox.status <> 'available' then
    return jsonb_build_object('error', 'lootbox_unavailable');
  end if;

  select * into v_pos from public.positions where team_id = v_team.id;
  if not found then
    return jsonb_build_object('error', 'arrival_required');
  end if;

  select (value #>> '{}')::numeric into v_radius
  from public.game_config
  where event_id = v_event.id and key = 'lootbox_claim_radius_m';

  if v_radius is null or v_radius <= 0 then
    raise exception 'config_not_configured' using errcode = 'P0001';
  end if;

  v_distance := extensions.st_distance(v_lootbox.geom, v_pos.geom);
  if v_distance > v_radius then
    return jsonb_build_object('error', 'lootbox_too_far');
  end if;

  if v_lootbox.gate_id is not null and not exists (
    select 1
    from public.lootbox_gate_passes gp
    where gp.lootbox_id = v_lootbox.id
      and gp.team_id = v_team.id
  ) then
    return jsonb_build_object('error', 'gate_required');
  end if;

  if jsonb_typeof(v_lootbox.drop_table) = 'array'
     and jsonb_array_length(v_lootbox.drop_table) > 0 then
    v_table := v_lootbox.drop_table;
  else
    select value -> v_lootbox.tier into v_table
    from public.game_config
    where event_id = v_event.id and key = 'lootbox_drop_tables';

    if v_table is null
       or jsonb_typeof(v_table) <> 'array'
       or jsonb_array_length(v_table) = 0 then
      select value -> 'default' into v_table
      from public.game_config
      where event_id = v_event.id and key = 'lootbox_drop_tables';
      v_table_is_default := true;
    end if;
  end if;

  if v_table is null
     or jsonb_typeof(v_table) <> 'array'
     or jsonb_array_length(v_table) = 0 then
    raise exception 'lootbox_config' using errcode = 'P0001';
  end if;

  select (value #>> '{}')::integer into v_unlock
  from public.game_config
  where event_id = v_event.id and key = 'imposter_unlock_minute';

  v_imposter_allowed := not v_team.is_imposter
    and (
      v_event.starts_at is null
      or pg_catalog.now() >= v_event.starts_at
        + make_interval(mins => greatest(coalesce(v_unlock, 0), 0))
    );

  -- Filter imposter rewards, then roll over the remaining weights. A table
  -- that becomes empty falls back once to the configured default table.
  <<eligible>>
  loop
    v_total_weight := 0;

    for v_entry in
      select value from jsonb_array_elements(v_table)
    loop
      v_kind := lower(coalesce(v_entry ->> 'kind', ''));
      v_weight := coalesce((v_entry ->> 'weight')::numeric, 0);

      if v_kind not in ('energy', 'points', 'imposter')
         or v_weight <= 0
         or (v_kind = 'imposter' and not v_imposter_allowed) then
        continue;
      end if;

      v_total_weight := v_total_weight + v_weight;
    end loop;

    exit eligible when v_total_weight > 0;

    if v_table_is_default then
      raise exception 'lootbox_config' using errcode = 'P0001';
    end if;

    select value -> 'default' into v_table
    from public.game_config
    where event_id = v_event.id and key = 'lootbox_drop_tables';

    v_table_is_default := true;

    if v_table is null
       or jsonb_typeof(v_table) <> 'array'
       or jsonb_array_length(v_table) = 0 then
      raise exception 'lootbox_config' using errcode = 'P0001';
    end if;
  end loop;

  if v_total_weight <= 0 then
    raise exception 'lootbox_config' using errcode = 'P0001';
  end if;

  v_roll := pg_catalog.random() * v_total_weight;

  for v_entry in
    select value from jsonb_array_elements(v_table)
  loop
    v_kind := lower(coalesce(v_entry ->> 'kind', ''));
    v_weight := coalesce((v_entry ->> 'weight')::numeric, 0);

    if v_kind not in ('energy', 'points', 'imposter')
       or v_weight <= 0
       or (v_kind = 'imposter' and not v_imposter_allowed) then
      continue;
    end if;

    v_cursor := v_cursor + v_weight;
    v_last_kind := v_kind;
    v_amount := coalesce((v_entry ->> 'amount')::integer, 0);
    v_last_amount := v_amount;

    if v_roll <= v_cursor then
      exit;
    end if;

    v_kind := null;
    v_amount := null;
  end loop;

  if v_kind is null then
    v_kind := v_last_kind;
    v_amount := v_last_amount;
  end if;

  if v_kind is null or v_kind not in ('energy', 'points', 'imposter') then
    raise exception 'lootbox_config' using errcode = 'P0001';
  end if;

  if v_kind = 'imposter' then
    v_amount := 1;
  else
    v_amount := greatest(coalesce(v_amount, 0), 0);
  end if;

  if v_kind = 'energy' and v_event.phase = 'rush' then
    v_amount := v_amount * 2;
  end if;

  insert into public.lootbox_claims (
    lootbox_id, team_id, reward_kind, reward_amount, idempotency_key
  ) values (
    v_lootbox.id, v_team.id, v_kind, v_amount, v_key
  )
  on conflict (lootbox_id) do nothing
  returning claimed_at into v_claimed_at;

  if v_claimed_at is null then
    select * into v_claim
    from public.lootbox_claims
    where lootbox_id = v_lootbox.id;

    if not found then
      raise exception 'lootbox_claim_failed' using errcode = 'P0001';
    end if;

    if v_claim.team_id <> v_team.id then
      raise exception 'already_looted' using errcode = 'P0001';
    end if;

    select points_cached, energy_cached, is_imposter
    into v_points, v_energy, v_is_imposter
    from public.teams
    where id = v_team.id;

    return jsonb_build_object(
      'lootbox_id', v_claim.lootbox_id,
      'reward', jsonb_build_object(
        'kind', v_claim.reward_kind,
        'amount', v_claim.reward_amount
      ),
      'energy', v_energy,
      'points', v_points,
      'is_imposter', v_is_imposter,
      'claimed_at', v_claim.claimed_at
    );
  end if;

  update public.lootboxes
    set status = 'looted'
  where id = v_lootbox.id;

  if v_kind = 'energy' then
    if v_amount > 0 then
      insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
      values (v_team.id, v_amount, 'lootbox_energy', 'lootbox_claims', v_lootbox.id);

      update public.teams
        set energy_cached = energy_cached + v_amount
      where id = v_team.id;
    end if;
  elsif v_kind = 'points' then
    if v_amount > 0 then
      insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
      values (v_team.id, v_amount, 'lootbox_points', 'lootbox_claims', v_lootbox.id);

      update public.teams
        set points_cached = points_cached + v_amount
      where id = v_team.id;
    end if;
  else
    update public.teams
      set is_imposter = true
    where id = v_team.id;
  end if;

  select points_cached, energy_cached, is_imposter
  into v_points, v_energy, v_is_imposter
  from public.teams
  where id = v_team.id;

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_event.id,
    'ev:' || v_event.id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'lootbox.opened',
      'lootbox_id', v_lootbox.id,
      'reward', jsonb_build_object('kind', v_kind, 'amount', v_amount),
      'energy', v_energy,
      'points', v_points,
      'claimed_at', v_claimed_at
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_event.id,
    'ev:' || v_event.id::text || ':public',
    jsonb_build_object(
      'kind', 'lootbox.looted',
      'lootbox_id', v_lootbox.id,
      'tier', v_lootbox.tier,
      'team_id', v_team.id,
      'team_name', v_team.name,
      'claimed_at', v_claimed_at
    )
  );

  return jsonb_build_object(
    'lootbox_id', v_lootbox.id,
    'reward', jsonb_build_object('kind', v_kind, 'amount', v_amount),
    'energy', v_energy,
    'points', v_points,
    'is_imposter', v_is_imposter,
    'claimed_at', v_claimed_at
  );
end;
$$;

revoke all on function public.rpc_open_lootbox(uuid, text) from public;
grant execute on function public.rpc_open_lootbox(uuid, text) to authenticated;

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
