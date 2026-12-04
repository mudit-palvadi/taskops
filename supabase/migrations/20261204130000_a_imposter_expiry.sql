-- 0029 - clear the imposter marker when the sabotage effect ends
-- A natural zone-block expiry or a meltdown resolution/failure clears the
-- imposter team's marker. An admin cancel is different: it returns the power,
-- so the team stays an imposter and can start another sabotage.
-- The one-minute tick expires zone blocks and broadcasts the change.
create or replace function public.resolve_meltdown(
  p_meltdown_id uuid,
  p_outcome text,
  p_actor uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_meltdown public.meltdowns%rowtype;
  v_sabotage public.sabotages%rowtype;
  v_pct integer;
  v_scope text;
  v_split text;
  v_imposter uuid;
  v_team record;
  v_points integer;
  v_energy integer;
  v_bounty integer := 0;
  v_energy_bounty integer := 0;
  v_pot integer := 0;
  v_share integer := 0;
  v_clearing record;
  v_payload jsonb;
begin
  if p_outcome is null or p_outcome not in ('resolved', 'failed') then
    raise exception 'invalid_outcome' using errcode = 'P0001';
  end if;

  select * into v_meltdown
  from public.meltdowns
  where id = p_meltdown_id
  for update;

  if not found then
    raise exception 'meltdown_not_found' using errcode = 'P0001';
  end if;

  if v_meltdown.state <> 'active' then
    raise exception 'meltdown_not_active' using errcode = 'P0001';
  end if;

  select * into v_sabotage
  from public.sabotages
  where id = v_meltdown.sabotage_id;

  if not found then
    raise exception 'meltdown_not_found' using errcode = 'P0001';
  end if;

  select (value #>> '{}') into v_scope
  from public.game_config
  where event_id = v_sabotage.event_id and key = 'meltdown_penalty_scope';

  select (value #>> '{}') into v_split
  from public.game_config
  where event_id = v_sabotage.event_id and key = 'meltdown_payout_split';

  if v_scope is null or v_scope not in ('points', 'points_energy')
     or v_split is null or v_split not in ('each', 'split') then
    raise exception 'meltdown_config' using errcode = 'P0001';
  end if;

  v_pct := v_meltdown.penalty_pct;
  v_imposter := v_sabotage.imposter_team_id;

  if p_outcome = 'failed' then
    for v_team in
      select * from public.teams
      where event_id = v_sabotage.event_id
        and id <> v_imposter
    loop
      v_points := round(v_team.points_cached * v_pct / 100.0)::integer;
      if v_points > 0 then
        v_points := least(v_points, greatest(v_team.points_cached, 0));

        insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
        values (v_team.id, -v_points, 'meltdown_penalty', 'meltdowns', v_meltdown.id);

        update public.teams
          set points_cached = points_cached - v_points
        where id = v_team.id;

        v_bounty := v_bounty + v_points;
      end if;

      if v_scope = 'points_energy' then
        v_energy := round(v_team.energy_cached * v_pct / 100.0)::integer;
        if v_energy > 0 then
          v_energy := least(v_energy, greatest(v_team.energy_cached, 0));

          insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
          values (v_team.id, -v_energy, 'meltdown_penalty', 'meltdowns', v_meltdown.id);

          update public.teams
            set energy_cached = energy_cached - v_energy
          where id = v_team.id;

          v_energy_bounty := v_energy_bounty + v_energy;
        end if;
      end if;
    end loop;

    if v_bounty > 0 then
      insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
      values (v_imposter, v_bounty, 'meltdown_bounty', 'meltdowns', v_meltdown.id);

      update public.teams
        set points_cached = points_cached + v_bounty
      where id = v_imposter;
    end if;

    if v_energy_bounty > 0 then
      insert into public.energy_ledger (team_id, delta, reason, ref_table, ref_id)
      values (v_imposter, v_energy_bounty, 'meltdown_bounty', 'meltdowns', v_meltdown.id);

      update public.teams
        set energy_cached = energy_cached + v_energy_bounty
      where id = v_imposter;
    end if;

    update public.meltdowns set state = 'failed' where id = v_meltdown.id;
    update public.sabotages
      set state = 'failed', resolved_at = pg_catalog.now()
    where id = v_sabotage.id;

    update public.teams
      set is_imposter = false
    where id = v_imposter;

    v_payload := jsonb_build_object(
      'kind', 'meltdown.failed',
      'meltdown_id', v_meltdown.id,
      'state', 'failed',
      'penalty_pct', v_pct,
      'bounty', v_bounty,
      'energy_bounty', v_energy_bounty
    );

    insert into public.audit_log (actor_uid, action, payload)
    values (
      p_actor,
      case when p_actor is null then 'system.meltdown_failed' else 'admin.meltdown_failed' end,
      v_payload
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (v_sabotage.event_id, 'ev:' || v_sabotage.event_id::text || ':public', v_payload);

    insert into public.broadcast_outbox (event_id, topic, payload)
    select
      v_sabotage.event_id,
      'ev:' || v_sabotage.event_id::text || ':team:' || t.id::text,
      v_payload
    from public.teams t
    where t.event_id = v_sabotage.event_id;

    return v_payload;
  end if;

  -- resolved: mint the projected pot and pay the clearing teams.
  for v_team in
    select * from public.teams
    where event_id = v_sabotage.event_id
      and id <> v_imposter
  loop
    v_points := round(v_team.points_cached * v_pct / 100.0)::integer;
    v_points := least(v_points, greatest(v_team.points_cached, 0));
    v_pot := v_pot + v_points;
  end loop;

  v_share := case
    when v_split = 'each' then round(v_pot / 2.0)::integer
    else round(v_pot / 4.0)::integer
  end;

  for v_clearing in
    select distinct team_id
    from public.meltdown_fixes
    where meltdown_id = v_meltdown.id
  loop
    if v_share > 0 then
      insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
      values (v_clearing.team_id, v_share, 'meltdown_payout', 'meltdowns', v_meltdown.id);

      update public.teams
        set points_cached = points_cached + v_share
      where id = v_clearing.team_id;
    end if;
  end loop;

  update public.meltdowns set state = 'resolved' where id = v_meltdown.id;
  update public.sabotages
    set state = 'resolved', resolved_at = pg_catalog.now()
  where id = v_sabotage.id;

  update public.teams
    set is_imposter = false
  where id = v_imposter;

  v_payload := jsonb_build_object(
    'kind', 'meltdown.resolved',
    'meltdown_id', v_meltdown.id,
    'state', 'resolved',
    'penalty_pct', v_pct,
    'pot', v_pot,
    'payout', v_share
  );

  insert into public.audit_log (actor_uid, action, payload)
  values (
    p_actor,
    case when p_actor is null then 'system.meltdown_resolved' else 'admin.meltdown_resolved' end,
    v_payload
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (v_sabotage.event_id, 'ev:' || v_sabotage.event_id::text || ':public', v_payload);

  insert into public.broadcast_outbox (event_id, topic, payload)
  select
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':team:' || t.id::text,
    v_payload
  from public.teams t
  where t.event_id = v_sabotage.event_id;

  return v_payload;
end;
$$;

create or replace function public.tick_meltdowns()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_meltdown public.meltdowns%rowtype;
  v_sabotage public.sabotages%rowtype;
  v_elapsed integer;
  v_pct integer;
  v_event_id uuid;
  v_payload jsonb;
  v_changed integer := 0;
begin
  for v_sabotage in
    select * from public.sabotages
    where kind = 'zone_lockout'
      and state = 'active'
      and ends_at is not null
      and ends_at <= pg_catalog.now()
    for update
  loop
    update public.sabotages
      set state = 'resolved', resolved_at = pg_catalog.now()
    where id = v_sabotage.id;

    update public.teams
      set is_imposter = false
    where id = v_sabotage.imposter_team_id;

    v_payload := jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'resolved'
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (
      v_sabotage.event_id,
      'ev:' || v_sabotage.event_id::text || ':public',
      v_payload
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (
      v_sabotage.event_id,
      'ev:' || v_sabotage.event_id::text || ':team:' || v_sabotage.imposter_team_id::text,
      v_payload
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (
      v_sabotage.event_id,
      'ev:' || v_sabotage.event_id::text || ':public',
      jsonb_build_object('kind', 'blackout.changed')
    );

    v_changed := v_changed + 1;
  end loop;
  for v_meltdown in
    select * from public.meltdowns where state = 'active'
  loop
    select * into v_meltdown
    from public.meltdowns
    where id = v_meltdown.id
    for update;

    if not found or v_meltdown.state <> 'active' then
      continue;
    end if;

    v_elapsed := floor(
      extract(epoch from (pg_catalog.now() - v_meltdown.started_at))
    )::integer;

    v_pct := case
      when v_elapsed < 120 then 10
      when v_elapsed < 240 then 15
      when v_elapsed < 360 then 20
      else 25
    end;

    if v_meltdown.expires_at <= pg_catalog.now() then
      if v_pct <> v_meltdown.penalty_pct then
        update public.meltdowns set penalty_pct = v_pct where id = v_meltdown.id;
      end if;

      perform public.resolve_meltdown(v_meltdown.id, 'failed', null);
      v_changed := v_changed + 1;
      continue;
    end if;

    if v_pct <> v_meltdown.penalty_pct then
      update public.meltdowns set penalty_pct = v_pct where id = v_meltdown.id;

      select event_id into v_event_id
      from public.sabotages
      where id = v_meltdown.sabotage_id;

      v_payload := jsonb_build_object(
        'kind', 'meltdown.tick',
        'meltdown_id', v_meltdown.id,
        'penalty_pct', v_pct,
        'expires_at', v_meltdown.expires_at
      );

      insert into public.broadcast_outbox (event_id, topic, payload)
      values (v_event_id, 'ev:' || v_event_id::text || ':public', v_payload);

      insert into public.broadcast_outbox (event_id, topic, payload)
      select
        v_event_id,
        'ev:' || v_event_id::text || ':team:' || t.id::text,
        v_payload
      from public.teams t
      where t.event_id = v_event_id;

      v_changed := v_changed + 1;
    end if;
  end loop;

  return v_changed;
end;
$$;

revoke all on function public.tick_meltdowns() from public;
