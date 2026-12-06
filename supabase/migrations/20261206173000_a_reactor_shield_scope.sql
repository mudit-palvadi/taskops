-- Reactor meltdowns spare the imposter team and any team whose Sabotage
-- Shield absorbs the event. A spared shield is spent when the meltdown starts,
-- and its team sees a shield-used marker instead of the meltdown state.

alter table public.meltdowns
  add column if not exists spared_team_ids uuid[] not null default '{}';

alter table public.teams
  add column if not exists shield_used_at timestamptz,
  add column if not exists shield_used_sabotage_id uuid;

-- Consume the shields that absorb a reactor start and remember the spared
-- teams on the meltdown so the penalty, payout, and snapshot stay consistent.
create or replace function public.consume_reactor_shields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event uuid;
  v_imposter uuid;
  v_spared uuid[];
begin
  select s.event_id, s.imposter_team_id
  into v_event, v_imposter
  from public.sabotages s
  where s.id = new.sabotage_id;

  select coalesce(array_agg(t.id order by t.id), '{}'::uuid[])
  into v_spared
  from public.teams t
  where t.event_id = v_event
    and t.id <> v_imposter
    and t.shield_until is not null
    and t.shield_until > pg_catalog.now();

  update public.teams
  set shield_until = null,
      shield_used_at = pg_catalog.now(),
      shield_used_sabotage_id = new.sabotage_id
  where id = any (v_spared);

  update public.meltdowns
  set spared_team_ids = v_spared
  where id = new.id;

  return null;
end;
$$;

drop trigger if exists consume_reactor_shields on public.meltdowns;
create trigger consume_reactor_shields
after insert on public.meltdowns
for each row execute function public.consume_reactor_shields();

-- A team whose shield absorbed the meltdown cannot clear its sites.
create or replace function public.guard_meltdown_fix_spared()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_spared uuid[];
begin
  select m.spared_team_ids
  into v_spared
  from public.meltdowns m
  where m.id = new.meltdown_id;

  if new.team_id = any (coalesce(v_spared, '{}'::uuid[])) then
    raise exception 'meltdown_shielded' using errcode = 'P0001';
  end if;

  return new;
end;
$$;

drop trigger if exists guard_meltdown_fix_spared on public.meltdown_fixes;
create trigger guard_meltdown_fix_spared
before insert on public.meltdown_fixes
for each row execute function public.guard_meltdown_fix_spared();

-- The failure penalty and the success pot skip the spared teams.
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
        and not (id = any (v_meltdown.spared_team_ids))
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
      and not (id = any (v_meltdown.spared_team_ids))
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

-- Keep the snapshot implementation as a private base so the public RPC can
-- scope the meltdown and attach the shield-used marker without duplicating
-- the large snapshot body.
alter function public.rpc_event_snapshot(bigint)
  rename to rpc_event_snapshot_base;

revoke all on function public.rpc_event_snapshot_base(bigint)
  from public, anon, authenticated;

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
  v_shield jsonb;
begin
  v_snapshot := public.rpc_event_snapshot_base(p_seq);

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    return v_snapshot;
  end if;

  select m.spared_team_ids
  into v_spared
  from public.meltdowns m
  join public.sabotages s on s.id = m.sabotage_id
  where m.state = 'active'
    and s.event_id = v_team.event_id
  order by m.started_at desc
  limit 1;

  if v_team.is_imposter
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
grant execute on function public.rpc_event_snapshot(bigint) to authenticated;
