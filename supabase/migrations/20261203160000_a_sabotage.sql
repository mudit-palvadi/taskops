-- 0025 — imposter sabotage (zone block)
-- The imposter team uses its single power to black out 1–3 zones. The block is
-- also a `zone_blackouts` row, so the map snapshot and the scoring guard see the
-- same state. The shield and the imposter team are exempt from the block; the
-- reactor/meltdown path is 1A.9.
--
-- The unlock minute and the block duration/zone maximum are event config; the
-- demo seed sets test placeholders. An event without them fails with
-- `config_not_configured`.

create or replace function public.rpc_use_imposter(
  p_kind public.sabotage_kind,
  p_zone_ids uuid[]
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
  v_existing public.sabotages%rowtype;
  v_unlock integer;
  v_duration integer;
  v_max integer;
  v_zones uuid[];
  v_zone_count integer;
  v_sabotage_id uuid;
  v_ends_at timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if not v_team.is_imposter then
    raise exception 'not_imposter' using errcode = 'P0001';
  end if;

  select * into v_event from public.events where id = v_team.event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_event.phase not in ('live', 'rush') then
    raise exception 'event_not_live' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.sabotages
  where event_id = v_team.event_id
    and imposter_team_id = v_team.id
    and state <> 'cancelled'
  order by started_at desc
  limit 1;

  if found then
    if v_existing.state = 'active' then
      return jsonb_build_object(
        'sabotage_id', v_existing.id,
        'kind', v_existing.kind,
        'ends_at', v_existing.ends_at
      );
    end if;

    raise exception 'no_imposter_power' using errcode = 'P0001';
  end if;

  select (value #>> '{}')::integer into v_unlock
  from public.game_config
  where event_id = v_team.event_id and key = 'imposter_unlock_minute';

  select (value #>> '{}')::integer into v_duration
  from public.game_config
  where event_id = v_team.event_id and key = 'zone_block_duration_s';

  select (value #>> '{}')::integer into v_max
  from public.game_config
  where event_id = v_team.event_id and key = 'zone_block_max_zones';

  if v_unlock is null or v_unlock < 0
     or v_duration is null or v_duration <= 0
     or v_max is null or v_max < 1 or v_max > 3 then
    raise exception 'config_not_configured' using errcode = 'P0001';
  end if;

  if v_event.starts_at is null
     or pg_catalog.now() < v_event.starts_at + make_interval(mins => v_unlock) then
    raise exception 'imposter_locked' using errcode = 'P0001';
  end if;

  if p_kind = 'reactor' then
    raise exception 'meltdown_not_implemented' using errcode = 'P0001';
  end if;

  if p_kind is null or p_kind <> 'zone_lockout' then
    raise exception 'invalid_sabotage' using errcode = 'P0001';
  end if;

  if p_zone_ids is null or cardinality(p_zone_ids) = 0 then
    raise exception 'zone_required' using errcode = 'P0001';
  end if;

  select array_agg(distinct z.id) into v_zones
  from public.zones z
  where z.event_id = v_team.event_id
    and z.id = any(p_zone_ids);

  v_zone_count := coalesce(cardinality(v_zones), 0);

  if v_zone_count <> cardinality(p_zone_ids) then
    raise exception 'zone_not_found' using errcode = 'P0001';
  end if;

  if v_zone_count > v_max then
    raise exception 'too_many_zones' using errcode = 'P0001';
  end if;

  v_ends_at := pg_catalog.now() + make_interval(secs => v_duration);

  insert into public.sabotages (
    event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
  ) values (
    v_team.event_id, p_kind, v_team.id, v_zones, 'active', pg_catalog.now(), v_ends_at
  )
  returning id into v_sabotage_id;

  insert into public.zone_blackouts (event_id, zone_ids, starts_at, ends_at, reason)
  values (v_team.event_id, v_zones, pg_catalog.now(), v_ends_at, 'sabotage');

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':public',
    jsonb_build_object(
      'kind', 'sabotage.started',
      'sabotage_id', v_sabotage_id,
      'sabotage_kind', p_kind,
      'imposter_team_id', v_team.id,
      'target_zone_ids', v_zones,
      'ends_at', v_ends_at
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'sabotage.started',
      'sabotage_id', v_sabotage_id,
      'sabotage_kind', p_kind,
      'target_zone_ids', v_zones,
      'ends_at', v_ends_at
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':public',
    jsonb_build_object('kind', 'blackout.changed')
  );

  return jsonb_build_object(
    'sabotage_id', v_sabotage_id,
    'kind', p_kind,
    'ends_at', v_ends_at
  );
end;
$$;

revoke all on function public.rpc_use_imposter(public.sabotage_kind, uuid[]) from public;
grant execute on function public.rpc_use_imposter(public.sabotage_kind, uuid[]) to authenticated;

create or replace function public.rpc_admin_inject_sabotage(
  p_team_id uuid,
  p_kind public.sabotage_kind,
  p_zone_ids uuid[],
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_team public.teams%rowtype;
  v_event public.events%rowtype;
  v_existing public.sabotages%rowtype;
  v_duration integer;
  v_max integer;
  v_zones uuid[];
  v_zone_count integer;
  v_sabotage_id uuid;
  v_ends_at timestamptz;
begin
  v_uid := public.assert_admin();

  select * into v_team from public.teams where id = p_team_id;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if not v_team.is_imposter then
    raise exception 'not_imposter' using errcode = 'P0001';
  end if;

  select * into v_event from public.events where id = v_team.event_id;
  if v_event.phase not in ('live', 'rush') then
    raise exception 'event_not_live' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.sabotages
  where event_id = v_team.event_id
    and imposter_team_id = v_team.id
    and state <> 'cancelled'
  limit 1;

  if found then
    raise exception 'sabotage_active' using errcode = 'P0001';
  end if;

  select (value #>> '{}')::integer into v_duration
  from public.game_config
  where event_id = v_team.event_id and key = 'zone_block_duration_s';

  select (value #>> '{}')::integer into v_max
  from public.game_config
  where event_id = v_team.event_id and key = 'zone_block_max_zones';

  if v_duration is null or v_duration <= 0
     or v_max is null or v_max < 1 or v_max > 3 then
    raise exception 'config_not_configured' using errcode = 'P0001';
  end if;

  if p_kind = 'reactor' then
    raise exception 'meltdown_not_implemented' using errcode = 'P0001';
  end if;

  if p_kind is null or p_kind <> 'zone_lockout' then
    raise exception 'invalid_sabotage' using errcode = 'P0001';
  end if;

  if p_zone_ids is null or cardinality(p_zone_ids) = 0 then
    raise exception 'zone_required' using errcode = 'P0001';
  end if;

  select array_agg(distinct z.id) into v_zones
  from public.zones z
  where z.event_id = v_team.event_id
    and z.id = any(p_zone_ids);

  v_zone_count := coalesce(cardinality(v_zones), 0);

  if v_zone_count <> cardinality(p_zone_ids) then
    raise exception 'zone_not_found' using errcode = 'P0001';
  end if;

  if v_zone_count > v_max then
    raise exception 'too_many_zones' using errcode = 'P0001';
  end if;

  v_ends_at := pg_catalog.now() + make_interval(secs => v_duration);

  insert into public.sabotages (
    event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
  ) values (
    v_team.event_id, p_kind, v_team.id, v_zones, 'active', pg_catalog.now(), v_ends_at
  )
  returning id into v_sabotage_id;

  insert into public.zone_blackouts (event_id, zone_ids, starts_at, ends_at, reason)
  values (v_team.event_id, v_zones, pg_catalog.now(), v_ends_at, 'sabotage');

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.inject_sabotage',
    jsonb_build_object(
      'sabotage_id', v_sabotage_id,
      'team_id', v_team.id,
      'kind', p_kind,
      'target_zone_ids', v_zones,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':public',
    jsonb_build_object(
      'kind', 'sabotage.started',
      'sabotage_id', v_sabotage_id,
      'sabotage_kind', p_kind,
      'imposter_team_id', v_team.id,
      'target_zone_ids', v_zones,
      'ends_at', v_ends_at
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'sabotage.started',
      'sabotage_id', v_sabotage_id,
      'sabotage_kind', p_kind,
      'target_zone_ids', v_zones,
      'ends_at', v_ends_at
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':public',
    jsonb_build_object('kind', 'blackout.changed')
  );

  return jsonb_build_object(
    'sabotage_id', v_sabotage_id,
    'team_id', v_team.id,
    'kind', p_kind,
    'ends_at', v_ends_at
  );
end;
$$;

revoke all on function public.rpc_admin_inject_sabotage(uuid, public.sabotage_kind, uuid[], text) from public;
grant execute on function public.rpc_admin_inject_sabotage(uuid, public.sabotage_kind, uuid[], text) to authenticated;

create or replace function public.rpc_admin_cancel_sabotage(
  p_sabotage_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_sabotage public.sabotages%rowtype;
  v_team public.teams%rowtype;
begin
  v_uid := public.assert_admin();

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_sabotage from public.sabotages where id = p_sabotage_id;
  if not found then
    raise exception 'sabotage_not_found' using errcode = 'P0001';
  end if;

  if v_sabotage.state <> 'active' then
    raise exception 'sabotage_not_active' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where id = v_sabotage.imposter_team_id;

  update public.sabotages
    set state = 'cancelled', resolved_at = pg_catalog.now()
  where id = v_sabotage.id;

  delete from public.zone_blackouts
  where event_id = v_sabotage.event_id
    and reason = 'sabotage'
    and zone_ids = v_sabotage.target_zone_ids
    and ends_at > pg_catalog.now();

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.cancel_sabotage',
    jsonb_build_object(
      'sabotage_id', v_sabotage.id,
      'team_id', v_sabotage.imposter_team_id,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':public',
    jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled'
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled'
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':public',
    jsonb_build_object('kind', 'blackout.changed')
  );

  return jsonb_build_object(
    'sabotage_id', v_sabotage.id,
    'state', 'cancelled',
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_cancel_sabotage(uuid, text) from public;
grant execute on function public.rpc_admin_cancel_sabotage(uuid, text) to authenticated;

create or replace function public.rpc_redeem_claim(
  p_claim_id uuid,
  p_quality text,
  p_volunteer_points integer
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_staff public.staff%rowtype;
  v_claim public.finish_claims%rowtype;
  v_task public.tasks%rowtype;
  v_team public.teams%rowtype;
  v_event public.events%rowtype;
  v_elapsed integer;
  v_time_mult numeric(5, 4);
  v_rush numeric(5, 4);
  v_total integer;
  v_checkin_id uuid;
  v_checkin public.checkins%rowtype;
  v_points integer;
  v_energy integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_staff from public.staff where auth_uid = v_uid and active;
  if not found then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;

  select * into v_claim from public.finish_claims where id = p_claim_id;
  if not found then
    raise exception 'claim_not_found' using errcode = 'P0001';
  end if;

  select * into v_task from public.tasks where id = v_claim.task_id;
  select * into v_team from public.teams where id = v_claim.team_id;
  select * into v_event from public.events where id = v_task.event_id;

  if not v_team.is_imposter
     and (v_team.shield_until is null or v_team.shield_until <= pg_catalog.now())
     and exists (
       select 1
       from public.zone_blackouts b
       where b.event_id = v_task.event_id
         and b.reason = 'sabotage'
         and b.starts_at <= pg_catalog.now()
         and b.ends_at > pg_catalog.now()
         and v_task.zone_id = any (b.zone_ids)
     ) then
    raise exception 'zone_blocked' using errcode = 'P0001';
  end if;

  if v_staff.role = 'volunteer' and v_task.station_id <> v_staff.station_id then
    raise exception 'station_mismatch' using errcode = 'P0001';
  end if;

  if v_claim.redeemed_at is not null then
    select * into v_checkin
    from public.checkins
    where session_id = v_claim.session_id;

    if not found then
      raise exception 'claim_already_redeemed' using errcode = 'P0001';
    end if;

    return jsonb_build_object(
      'checkin_id', v_checkin.id,
      'team_id', v_team.id,
      'task_id', v_task.id,
      'elapsed_seconds', v_checkin.elapsed_seconds,
      'base_points', v_checkin.base_awarded,
      'time_mult', v_checkin.time_mult,
      'rush_mult', v_checkin.rush_mult,
      'volunteer_points', v_checkin.volunteer_points,
      'total', round(
        v_checkin.base_awarded * v_checkin.time_mult * v_checkin.rush_mult
      )::integer + v_checkin.volunteer_points,
      'team_total', v_team.points_cached,
      'energy_awarded', v_checkin.energy_awarded,
      'energy', v_team.energy_cached
    );
  end if;

  if v_claim.voided_at is not null then
    raise exception 'claim_voided' using errcode = 'P0001';
  end if;

  v_elapsed := public.team_session_elapsed_at(v_claim.session_id, v_claim.created_at);
  v_time_mult := greatest(
    0.5::numeric,
    1.0::numeric - 0.10::numeric * floor(v_elapsed::numeric / 300.0)
  )::numeric(5, 4);
  v_rush := case when v_event.phase = 'rush' then 1.5::numeric else 1.0::numeric end;
  v_total := round(v_task.base_points * v_time_mult * v_rush)::integer
    + coalesce(p_volunteer_points, 0);

  select (value #>> '{}')::integer into v_energy
  from public.game_config
  where event_id = v_event.id and key = 'task_energy_reward';

  v_energy := greatest(coalesce(v_energy, 0), 0);

  insert into public.checkins (
    event_id, team_id, task_id, station_id, session_id, elapsed_seconds,
    quality, volunteer_points, base_awarded, time_mult, rush_mult, energy_awarded
  ) values (
    v_task.event_id, v_team.id, v_task.id, v_task.station_id, v_claim.session_id,
    v_elapsed, p_quality, coalesce(p_volunteer_points, 0), v_task.base_points,
    v_time_mult, v_rush, v_energy
  )
  on conflict (team_id, task_id) do nothing
  returning id into v_checkin_id;

  if v_checkin_id is null then
    select * into v_checkin
    from public.checkins
    where team_id = v_team.id and task_id = v_task.id;

    if not found then
      raise exception 'award_failed' using errcode = 'P0001';
    end if;
  else
    insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
    values (v_team.id, v_total, 'task_award', 'checkins', v_checkin_id);

    update public.teams
      set points_cached = points_cached + v_total
    where id = v_team.id;

    if v_energy > 0 then
      insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
      values (v_team.id, v_energy, 'task_energy', 'checkins', v_checkin_id);

      update public.teams
        set energy_cached = energy_cached + v_energy
      where id = v_team.id;
    end if;

    select * into v_checkin from public.checkins where id = v_checkin_id;
  end if;

  select points_cached, energy_cached into v_points, v_energy
  from public.teams
  where id = v_team.id;

  update public.finish_claims
    set redeemed_at = pg_catalog.now(), redeemed_by = v_staff.id
  where id = v_claim.id;

  update public.riddle_sessions
    set state = 'finished', finished_at = pg_catalog.now()
  where id = v_claim.session_id;

  update public.riddle_intervals
    set ended_at = v_claim.created_at, closed_by = 'finish'
  where session_id = v_claim.session_id and ended_at is null;

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_event.id,
    'ev:' || v_event.id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'award.redeemed',
      'team_id', v_team.id,
      'task_id', v_task.id,
      'points', v_total,
      'energy_awarded', v_checkin.energy_awarded
    )
  );

  return jsonb_build_object(
    'checkin_id', v_checkin.id,
    'team_id', v_team.id,
    'task_id', v_task.id,
    'elapsed_seconds', v_checkin.elapsed_seconds,
    'base_points', v_checkin.base_awarded,
    'time_mult', v_checkin.time_mult,
    'rush_mult', v_checkin.rush_mult,
    'volunteer_points', v_checkin.volunteer_points,
    'total', round(
      v_checkin.base_awarded * v_checkin.time_mult * v_checkin.rush_mult
    )::integer + v_checkin.volunteer_points,
    'team_total', v_points,
    'energy_awarded', v_checkin.energy_awarded,
    'energy', v_energy
  );
end;
$$;

revoke all on function public.rpc_redeem_claim(uuid, text, integer) from public;
grant execute on function public.rpc_redeem_claim(uuid, text, integer) to authenticated;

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

create or replace function public.rpc_team_me()
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_team public.teams%rowtype;
begin
  select *
    into v_team
  from public.teams
  where auth_uid = auth.uid();

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  return jsonb_build_object(
    'team_id', v_team.id,
    'name', v_team.name,
    'color', v_team.color,
    'points', v_team.points_cached,
    'energy', v_team.energy_cached,
    'is_imposter', v_team.is_imposter,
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
  );
end;
$$;

revoke all on function public.rpc_team_me() from public;
grant execute on function public.rpc_team_me() to authenticated;
