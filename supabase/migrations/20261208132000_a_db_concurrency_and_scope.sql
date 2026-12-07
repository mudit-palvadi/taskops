-- Lock the team row before read-modify-write energy/points updates, scope
-- imposter exemptions to the sabotage that caused the block, guard a re-grant
-- while a sabotage is active, and keep the radar scan table bounded.

-- 1) Shop purchase: serialise per-team purchases so two messages cannot both
--    pass the energy check and overwrite each other's balance. The idempotency
--    lookup runs after the lock, so a duplicate message sees the first result.
create or replace function public.rpc_purchase(
  p_item_code text,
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
  v_item public.items%rowtype;
  v_existing public.shop_purchases%rowtype;
  v_purchase_id uuid;
  v_qty integer;
  v_energy integer;
  v_payload jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where auth_uid = v_uid
  for update;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'idempotency_key_required' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.shop_purchases
  where idempotency_key = p_idempotency_key;

  if found then
    return v_existing.payload;
  end if;

  select * into v_event from public.events where id = v_team.event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_event.phase not in ('live', 'rush') then
    raise exception 'event_not_live' using errcode = 'P0001';
  end if;

  select * into v_item from public.items where code = p_item_code;
  if not found then
    raise exception 'item_not_found' using errcode = 'P0001';
  end if;

  if v_item.cost is null then
    raise exception 'item_not_configured' using errcode = 'P0001';
  end if;

  if v_item.purchase_limit is not null and (
    select count(*)
    from public.shop_purchases
    where team_id = v_team.id and item_code = v_item.code
  ) >= v_item.purchase_limit then
    raise exception 'purchase_limit_reached' using errcode = 'P0001';
  end if;

  if v_team.energy_cached < v_item.cost then
    raise exception 'insufficient_energy' using errcode = 'P0001';
  end if;

  select coalesce(qty, 0) + 1 into v_qty
  from public.team_items
  where team_id = v_team.id and item_code = v_item.code;

  v_qty := coalesce(v_qty, 1);
  v_energy := v_team.energy_cached - v_item.cost;
  v_payload := jsonb_build_object(
    'item_code', v_item.code,
    'qty', v_qty,
    'energy', v_energy
  );

  insert into public.shop_purchases (
    team_id, item_code, cost, idempotency_key, payload
  ) values (
    v_team.id, v_item.code, v_item.cost, p_idempotency_key, v_payload
  )
  returning id into v_purchase_id;

  insert into public.team_items (team_id, item_code, qty)
  values (v_team.id, v_item.code, 1)
  on conflict (team_id, item_code)
    do update set qty = public.team_items.qty + 1;

  insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
  values (v_team.id, -v_item.cost, 'shop_purchase', 'shop_purchases', v_purchase_id);

  update public.teams
    set energy_cached = v_energy
  where id = v_team.id;

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'energy.changed',
      'item_code', v_item.code,
      'energy', v_energy
    )
  );

  return v_payload;
end;
$$;

revoke all on function public.rpc_purchase(text, text) from public;
revoke all on function public.rpc_purchase(text, text) from anon;
grant execute on function public.rpc_purchase(text, text) to authenticated;

-- 2) Admin corrections: lock the row before the absolute write so a
--    simultaneous award or purchase is not overwritten.
create or replace function public.rpc_admin_correct_points(
  p_team_id uuid,
  p_delta integer,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_team public.teams%rowtype;
  v_total integer;
begin
  v_uid := public.assert_admin();

  if p_delta = 0 then
    raise exception 'invalid_delta' using errcode = 'P0001';
  end if;

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where id = p_team_id
  for update;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  v_total := v_team.points_cached + p_delta;
  if v_total < 0 then
    raise exception 'points_below_zero' using errcode = 'P0001';
  end if;

  insert into public.score_ledger (team_id, delta, reason)
  values (p_team_id, p_delta, 'admin_correction');

  update public.teams
    set points_cached = v_total
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.correct_points',
    jsonb_build_object(
      'team_id', p_team_id,
      'delta', p_delta,
      'reason', p_reason,
      'team_total', v_total
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object('kind', 'points', 'delta', p_delta)
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'delta', p_delta,
    'team_total', v_total
  );
end;
$$;

revoke all on function public.rpc_admin_correct_points(uuid, integer, text) from public;
revoke all on function public.rpc_admin_correct_points(uuid, integer, text) from anon;
grant execute on function public.rpc_admin_correct_points(uuid, integer, text) to authenticated;

create or replace function public.rpc_admin_correct_energy(
  p_team_id uuid,
  p_delta integer,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_team public.teams%rowtype;
  v_energy integer;
begin
  v_uid := public.assert_admin();

  if p_delta = 0 then
    raise exception 'invalid_delta' using errcode = 'P0001';
  end if;

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where id = p_team_id
  for update;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  v_energy := v_team.energy_cached + p_delta;
  if v_energy < 0 then
    raise exception 'energy_below_zero' using errcode = 'P0001';
  end if;

  insert into public.energy_ledger (team_id, delta, reason)
  values (p_team_id, p_delta, 'admin_correction');

  update public.teams
    set energy_cached = v_energy
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.correct_energy',
    jsonb_build_object(
      'team_id', p_team_id,
      'delta', p_delta,
      'reason', p_reason,
      'team_energy', v_energy
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object(
      'kind', 'energy.changed',
      'delta', p_delta,
      'energy', v_energy
    )
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'delta', p_delta,
    'team_energy', v_energy
  );
end;
$$;

revoke all on function public.rpc_admin_correct_energy(uuid, integer, text) from public;
revoke all on function public.rpc_admin_correct_energy(uuid, integer, text) from anon;
grant execute on function public.rpc_admin_correct_energy(uuid, integer, text) to authenticated;

-- 3) Admin re-grant: serialise with the expiry tick and refuse while the team
--    still has an active sabotage, so a re-grant cannot arm a second use of a
--    power that is already in flight.
create or replace function public.rpc_admin_grant_imposter(
  p_team_id uuid,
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
begin
  v_uid := public.assert_admin();

  select * into v_team
  from public.teams
  where id = p_team_id
  for update;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.sabotages
    where imposter_team_id = p_team_id
      and state = 'active'
  ) then
    raise exception 'sabotage_active' using errcode = 'P0001';
  end if;

  update public.teams
    set is_imposter = true
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.grant_imposter',
    jsonb_build_object('team_id', p_team_id, 'reason', p_reason)
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object('kind', 'imposter')
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'is_imposter', true,
    'changed', not v_team.is_imposter
  );
end;
$$;

revoke all on function public.rpc_admin_grant_imposter(uuid, text) from public;
revoke all on function public.rpc_admin_grant_imposter(uuid, text) from anon;
grant execute on function public.rpc_admin_grant_imposter(uuid, text) to authenticated;

-- 4) The imposter exemption belongs to the sabotage that owns the block, not
--    to any team currently carrying the marker.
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
  v_created boolean := false;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_staff from public.staff where auth_uid = v_uid and active;
  if not found then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;

  if p_volunteer_points is not null
     and (p_volunteer_points < 0 or p_volunteer_points > 100) then
    raise exception 'invalid_points' using errcode = 'P0001';
  end if;

  if p_quality is not null then
    p_quality := btrim(p_quality);
    if length(p_quality) > 120 then
      raise exception 'invalid_quality' using errcode = 'P0001';
    end if;
    if p_quality = '' then
      p_quality := null;
    end if;
  end if;

  select * into v_claim
  from public.finish_claims
  where id = p_claim_id
  for update;

  if not found then
    raise exception 'claim_not_found' using errcode = 'P0001';
  end if;

  select * into v_task from public.tasks where id = v_claim.task_id;
  select * into v_team from public.teams where id = v_claim.team_id;
  select * into v_event from public.events where id = v_task.event_id;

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

  if (v_team.shield_until is null or v_team.shield_until <= pg_catalog.now())
     and exists (
       select 1
       from public.zone_blackouts b
       join public.sabotages s
         on s.event_id = b.event_id
        and s.target_zone_ids = b.zone_ids
        and s.started_at = b.starts_at
        and s.ends_at = b.ends_at
       where b.event_id = v_task.event_id
         and b.reason = 'sabotage'
         and b.starts_at <= pg_catalog.now()
         and b.ends_at > pg_catalog.now()
         and v_task.zone_id = any (b.zone_ids)
         and s.imposter_team_id <> v_team.id
     ) then
    raise exception 'zone_blocked' using errcode = 'P0001';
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
    v_created := true;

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

  if v_created then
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
    'team_total', v_points,
    'energy_awarded', v_checkin.energy_awarded,
    'energy', v_energy
  );
end;
$$;

revoke all on function public.rpc_redeem_claim(uuid, text, integer) from public;
revoke all on function public.rpc_redeem_claim(uuid, text, integer) from anon;
grant execute on function public.rpc_redeem_claim(uuid, text, integer) to authenticated;

-- 5) A meltdown fix is refused only when the fixing team is the imposter that
--    started this meltdown, not when it carries the marker from another event
--    state.
create or replace function public.rpc_confirm_meltdown_fix(p_site_qr text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_site public.meltdown_sites%rowtype;
  v_meltdown public.meltdowns%rowtype;
  v_sabotage public.sabotages%rowtype;
  v_position public.positions%rowtype;
  v_proximity integer;
  v_max_age integer;
  v_cleared integer;
  v_payload jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select * into v_site
  from public.meltdown_sites
  where qr_code = upper(btrim(p_site_qr));

  if not found then
    raise exception 'site_not_found' using errcode = 'P0001';
  end if;

  select * into v_meltdown
  from public.meltdowns
  where id = v_site.meltdown_id
  for update;

  if not found
     or v_meltdown.state <> 'active'
     or pg_catalog.now() >= v_meltdown.expires_at then
    raise exception 'meltdown_not_active' using errcode = 'P0001';
  end if;

  -- Re-read after the meltdown lock so a concurrent fix on the same site
  -- resolves to site_already_green instead of a unique violation.
  select * into v_site
  from public.meltdown_sites
  where id = v_site.id
  for update;

  if not found then
    raise exception 'site_not_found' using errcode = 'P0001';
  end if;

  if v_site.state = 'green' then
    raise exception 'site_already_green' using errcode = 'P0001';
  end if;

  select * into v_sabotage from public.sabotages where id = v_meltdown.sabotage_id;

  if v_sabotage.event_id <> v_team.event_id then
    raise exception 'site_not_found' using errcode = 'P0001';
  end if;

  if v_sabotage.imposter_team_id = v_team.id then
    raise exception 'imposter_cannot_fix' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.meltdown_fixes
    where meltdown_id = v_meltdown.id and team_id = v_team.id
  ) then
    raise exception 'team_already_fixed' using errcode = 'P0001';
  end if;

  select (value #>> '{}')::integer into v_proximity
  from public.game_config
  where event_id = v_team.event_id and key = 'meltdown_site_proximity_m';

  select (value #>> '{}')::integer into v_max_age
  from public.game_config
  where event_id = v_team.event_id and key = 'meltdown_site_max_age_s';

  if v_proximity is null or v_proximity <= 0
     or v_max_age is null or v_max_age <= 0 then
    raise exception 'meltdown_config' using errcode = 'P0001';
  end if;

  select * into v_position from public.positions where team_id = v_team.id;

  if not found
     or v_position.geom is null
     or v_position.updated_at < pg_catalog.now() - make_interval(secs => v_max_age)
     or not extensions.st_dwithin(v_position.geom, v_site.geom, v_proximity) then
    raise exception 'site_too_far' using errcode = 'P0001';
  end if;

  insert into public.meltdown_fixes (meltdown_id, team_id, site_id)
  values (v_meltdown.id, v_team.id, v_site.id);

  update public.meltdown_sites
    set state = 'green', cleared_by_team_id = v_team.id, cleared_at = pg_catalog.now()
  where id = v_site.id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'meltdown.site_fixed',
    jsonb_build_object(
      'meltdown_id', v_meltdown.id,
      'site_id', v_site.id,
      'team_id', v_team.id
    )
  );

  select count(*) into v_cleared
  from public.meltdown_sites
  where meltdown_id = v_meltdown.id and state = 'green';

  if v_cleared < 2 then
    v_payload := jsonb_build_object(
      'kind', 'meltdown.site_cleared',
      'meltdown_id', v_meltdown.id,
      'site_id', v_site.id,
      'team_id', v_team.id,
      'state', 'green'
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (v_team.event_id, 'ev:' || v_team.event_id::text || ':public', v_payload);

    insert into public.broadcast_outbox (event_id, topic, payload)
    select
      v_team.event_id,
      'ev:' || v_team.event_id::text || ':team:' || t.id::text,
      v_payload
    from public.teams t
    where t.event_id = v_team.event_id;

    return jsonb_build_object(
      'site_id', v_site.id,
      'state', 'green',
      'meltdown_state', 'active'
    );
  end if;

  perform public.resolve_meltdown(v_meltdown.id, 'resolved', v_uid);

  return jsonb_build_object(
    'site_id', v_site.id,
    'state', 'green',
    'meltdown_state', 'resolved'
  );
end;
$$;

revoke all on function public.rpc_confirm_meltdown_fix(text) from public;
revoke all on function public.rpc_confirm_meltdown_fix(text) from anon;
grant execute on function public.rpc_confirm_meltdown_fix(text) to authenticated;

-- 6) Hide the active meltdown from the imposter that started it, using the
--    sabotage row, not the possibly-stale team marker.
create or replace function public.rpc_event_snapshot(p_seq bigint default 0)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_snapshot jsonb;
  v_spared uuid[];
  v_imposter uuid;
  v_shield jsonb;
begin
  v_snapshot := public.rpc_event_snapshot_base(p_seq);

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    return v_snapshot;
  end if;

  select m.spared_team_ids, s.imposter_team_id
  into v_spared, v_imposter
  from public.meltdowns m
  join public.sabotages s on s.id = m.sabotage_id
  where m.state = 'active'
    and s.event_id = v_team.event_id
  order by m.started_at desc
  limit 1;

  if v_team.id = v_imposter
     or v_team.id = any (coalesce(v_spared, '{}'::uuid[])) then
    v_snapshot := jsonb_set(v_snapshot, '{meltdown}', 'null'::jsonb, true);
  end if;

  select jsonb_build_object(
    'sabotage_id', s.id,
    'used_at', v_team.shield_used_at
  )
  into v_shield
  from public.sabotages s
  join public.meltdowns m on m.sabotage_id = s.id
  where s.id = v_team.shield_used_sabotage_id
    and s.state = 'active'
    and m.state = 'active'
  limit 1;

  v_snapshot := jsonb_set(
    v_snapshot,
    '{team,shield_used}',
    coalesce(v_shield, 'null'::jsonb),
    true
  );

  return v_snapshot;
end;
$$;

revoke all on function public.rpc_event_snapshot(bigint) from public;
revoke all on function public.rpc_event_snapshot(bigint) from anon;
grant execute on function public.rpc_event_snapshot(bigint) to authenticated;

-- 7) Radar scans are ephemeral. Keep only the newest scan per team so a long
--    event cannot grow the table one 30-second payload at a time.
create or replace function public.prune_radar_scans()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.radar_scans
  where team_id = new.team_id
    and id <> new.id
    and not active;
  return null;
end;
$$;

drop trigger if exists prune_radar_scans on public.radar_scans;
create trigger prune_radar_scans
after insert on public.radar_scans
for each row execute function public.prune_radar_scans();

delete from public.radar_scans where not active;
