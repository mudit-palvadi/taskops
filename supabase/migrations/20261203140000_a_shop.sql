-- 0024 — energy, shop, and hint use
-- The items catalog is global; costs, limits, and the shield duration are
-- configuration. The demo seed sets test placeholders; an item without a price
-- fails with `item_not_configured`. Energy is append-only: purchases, task
-- awards, and voids write `energy_ledger` and update the cached total.

alter table public.checkins
  add column energy_awarded integer not null default 0;

alter table public.shop_purchases
  add column payload jsonb not null default '{}'::jsonb;

create table public.item_uses (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams (id) on delete cascade,
  item_code text not null references public.items (code) on delete restrict,
  idempotency_key text not null unique,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index item_uses_team_idx on public.item_uses (team_id, created_at);
alter table public.item_uses enable row level security;

insert into public.items (code, name, cost, purchase_limit, config)
values
  ('shield', 'Sabotage Shield', null, 1, '{}'::jsonb),
  ('radar', 'Radar', null, null, '{}'::jsonb),
  ('hint', 'Riddle Hint', null, null, '{}'::jsonb)
on conflict (code) do nothing;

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

  select * into v_team from public.teams where auth_uid = v_uid;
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
grant execute on function public.rpc_purchase(text, text) to authenticated;

create or replace function public.rpc_use_item(
  p_item_code text,
  p_target text,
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
  v_existing public.item_uses%rowtype;
  v_use_id uuid;
  v_qty integer;
  v_payload jsonb;
  v_task public.tasks%rowtype;
  v_duration integer;
  v_shield_until timestamptz;
  v_hint_payload jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'idempotency_key_required' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.item_uses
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

  -- A hint already bought for this task is returned before the qty check, so
  -- reopening the sheet does not consume another hint.
  if v_item.code = 'hint' then
    if p_target is null or btrim(p_target) = '' then
      raise exception 'task_not_found' using errcode = 'P0001';
    end if;

    select * into v_task
    from public.tasks
    where id::text = p_target and event_id = v_team.event_id;

    if not found then
      raise exception 'task_not_found' using errcode = 'P0001';
    end if;

    if v_task.hint_md is null or btrim(v_task.hint_md) = '' then
      raise exception 'hint_not_available' using errcode = 'P0001';
    end if;

    select payload into v_hint_payload
    from public.item_uses
    where team_id = v_team.id
      and item_code = 'hint'
      and payload ->> 'task_id' = v_task.id::text
    order by created_at desc
    limit 1;

    if found then
      return v_hint_payload || jsonb_build_object('already_used', true);
    end if;
  end if;

  select qty into v_qty
  from public.team_items
  where team_id = v_team.id and item_code = v_item.code
  for update;

  if coalesce(v_qty, 0) <= 0 then
    raise exception 'item_not_owned' using errcode = 'P0001';
  end if;

  if v_item.code = 'shield' then
    if v_team.shield_until is not null and v_team.shield_until > pg_catalog.now() then
      raise exception 'shield_active' using errcode = 'P0001';
    end if;

    v_duration := (v_item.config ->> 'duration_s')::integer;
    if v_duration is null or v_duration <= 0 then
      raise exception 'item_not_configured' using errcode = 'P0001';
    end if;

    v_shield_until := pg_catalog.now() + make_interval(secs => v_duration);
    v_payload := jsonb_build_object(
      'item_code', v_item.code,
      'effect', 'active',
      'shield_until', v_shield_until
    );
  elsif v_item.code = 'hint' then
    v_payload := jsonb_build_object(
      'item_code', v_item.code,
      'effect', 'hint',
      'task_id', v_task.id,
      'hint', v_task.hint_md,
      'already_used', false
    );
  elsif v_item.code = 'radar' then
    v_payload := jsonb_build_object(
      'item_code', v_item.code,
      'effect', 'consumed'
    );
  else
    raise exception 'item_not_supported' using errcode = 'P0001';
  end if;

  insert into public.item_uses (team_id, item_code, idempotency_key, payload)
  values (v_team.id, v_item.code, p_idempotency_key, v_payload)
  on conflict (idempotency_key) do nothing
  returning id into v_use_id;

  if v_use_id is null then
    select payload into v_hint_payload
    from public.item_uses
    where idempotency_key = p_idempotency_key;

    return v_hint_payload;
  end if;

  update public.team_items
    set qty = qty - 1, used_at = pg_catalog.now()
  where team_id = v_team.id and item_code = v_item.code;

  if v_item.code = 'shield' then
    update public.teams
      set shield_until = v_shield_until
    where id = v_team.id;
  end if;

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object('kind', 'energy.changed', 'item_code', v_item.code)
  );

  return v_payload;
end;
$$;

revoke all on function public.rpc_use_item(text, text, text) from public;
grant execute on function public.rpc_use_item(text, text, text) to authenticated;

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

create or replace function public.rpc_admin_void_award(
  p_checkin_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_checkin public.checkins%rowtype;
  v_team public.teams%rowtype;
  v_award integer;
  v_existing public.score_ledger%rowtype;
  v_total integer;
  v_energy_delta integer := 0;
  v_energy integer;
begin
  v_uid := public.assert_admin();

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_checkin
  from public.checkins
  where id = p_checkin_id;

  if not found then
    raise exception 'checkin_not_found' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where id = v_checkin.team_id;

  v_award := round(
    v_checkin.base_awarded * v_checkin.time_mult * v_checkin.rush_mult
  )::integer + v_checkin.volunteer_points;

  select * into v_existing
  from public.score_ledger
  where team_id = v_checkin.team_id
    and reason = 'admin_void'
    and ref_table = 'checkins'
    and ref_id = v_checkin.id
  limit 1;

  if found then
    select coalesce(delta, 0) into v_energy_delta
    from public.energy_ledger
    where team_id = v_checkin.team_id
      and reason = 'admin_void'
      and ref_table = 'checkins'
      and ref_id = v_checkin.id
    limit 1;

    select energy_cached into v_energy
    from public.teams
    where id = v_team.id;

    return jsonb_build_object(
      'checkin_id', v_checkin.id,
      'team_id', v_team.id,
      'delta', v_existing.delta,
      'team_total', v_team.points_cached,
      'energy_delta', coalesce(v_energy_delta, 0),
      'energy', v_energy,
      'changed', false
    );
  end if;

  v_total := v_team.points_cached - v_award;
  if v_total < 0 then
    raise exception 'points_below_zero' using errcode = 'P0001';
  end if;

  insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
  values (v_checkin.team_id, -v_award, 'admin_void', 'checkins', v_checkin.id);

  update public.teams
    set points_cached = v_total
  where id = v_team.id;

  if v_checkin.energy_awarded > 0 then
    v_energy_delta := -v_checkin.energy_awarded;

    insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
    values (v_checkin.team_id, v_energy_delta, 'admin_void', 'checkins', v_checkin.id);

    update public.teams
      set energy_cached = energy_cached + v_energy_delta
    where id = v_team.id;
  end if;

  select energy_cached into v_energy
  from public.teams
  where id = v_team.id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.void_award',
    jsonb_build_object(
      'checkin_id', v_checkin.id,
      'team_id', v_team.id,
      'delta', -v_award,
      'energy_delta', v_energy_delta,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_checkin.event_id,
    'ev:' || v_checkin.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'points',
      'delta', -v_award,
      'energy_delta', v_energy_delta,
      'energy', v_energy
    )
  );

  return jsonb_build_object(
    'checkin_id', v_checkin.id,
    'team_id', v_team.id,
    'delta', -v_award,
    'team_total', v_total,
    'energy_delta', v_energy_delta,
    'energy', v_energy,
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_void_award(uuid, text) from public;
grant execute on function public.rpc_admin_void_award(uuid, text) to authenticated;

-- Shop items expose their purchase limit, and admin check-ins expose the
-- energy awarded, so both surfaces can render energy and shop state.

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
      'energy_awarded', c.energy_awarded,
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
