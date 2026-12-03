-- 0026 — meltdown resolve, site fixes, and tick
-- The reactor branch in the sabotage RPCs (0026 also replaces those functions)
-- creates the meltdown and its two sites. This part owns the site fix, the
-- success payout, the failure penalty/bounty, and the tick that advances the
-- penalty and fails at the expiry.
--
-- The penalty steps [10,15,20,25] are the PRD §6 spec; the demo config supplies
-- the duration, sites, proximity, max age, split, and scope as placeholders.

create unique index score_ledger_meltdown_once
  on public.score_ledger (team_id, reason, ref_id)
  where reason in ('meltdown_penalty', 'meltdown_bounty', 'meltdown_payout');

create unique index energy_ledger_meltdown_once
  on public.energy_ledger (team_id, reason, ref_id)
  where reason in ('meltdown_penalty', 'meltdown_bounty');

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
    case when p_actor is null then 'system.meltdown_resolved' else 'meltdown.resolved' end,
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

revoke all on function public.resolve_meltdown(uuid, text, uuid) from public;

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

  if v_team.is_imposter then
    raise exception 'imposter_cannot_fix' using errcode = 'P0001';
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

  select * into v_sabotage from public.sabotages where id = v_meltdown.sabotage_id;

  if v_sabotage.event_id <> v_team.event_id then
    raise exception 'site_not_found' using errcode = 'P0001';
  end if;

  if v_site.state = 'green' then
    raise exception 'site_already_green' using errcode = 'P0001';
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
grant execute on function public.rpc_confirm_meltdown_fix(text) to authenticated;

create or replace function public.rpc_resolve_meltdown(
  p_meltdown_id uuid,
  p_outcome text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
begin
  v_uid := public.assert_admin();
  return public.resolve_meltdown(p_meltdown_id, p_outcome, v_uid);
end;
$$;

revoke all on function public.rpc_resolve_meltdown(uuid, text) from public;
grant execute on function public.rpc_resolve_meltdown(uuid, text) to authenticated;

create or replace function public.tick_meltdowns()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_meltdown public.meltdowns%rowtype;
  v_elapsed integer;
  v_pct integer;
  v_event_id uuid;
  v_payload jsonb;
  v_changed integer := 0;
begin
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

    if v_meltdown.expires_at <= pg_catalog.now() or v_elapsed >= 480 then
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

select cron.schedule(
  'taskops-meltdown-tick',
  '* * * * *',
  $$select public.tick_meltdowns()$$
);

-- 0026 addendum — reactor start/cancel RPCs and scoped meltdown snapshot
-- The functions below supersede their 0025/0024 definitions. The reactor
-- branch starts a meltdown without requiring zone-block config, and a cancel
-- fails the meltdown without applying any penalty.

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
  v_meltdown_id uuid;
  v_meltdown_duration_raw jsonb;
  v_meltdown_duration integer;
  v_sites jsonb;
  v_ends_at timestamptz;
  v_payload jsonb;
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

  if v_unlock is null or v_unlock < 0 then
    raise exception 'config_not_configured' using errcode = 'P0001';
  end if;

  if v_event.starts_at is null
     or pg_catalog.now() < v_event.starts_at + make_interval(mins => v_unlock) then
    raise exception 'imposter_locked' using errcode = 'P0001';
  end if;

  if p_kind = 'reactor' then
    if exists (
      select 1
      from public.meltdowns m
      join public.sabotages s on s.id = m.sabotage_id
      where s.event_id = v_team.event_id
        and m.state = 'active'
    ) then
      raise exception 'meltdown_active' using errcode = 'P0001';
    end if;

    select value into v_meltdown_duration_raw
    from public.game_config
    where event_id = v_team.event_id and key = 'meltdown_duration_s';

    select value into v_sites
    from public.game_config
    where event_id = v_team.event_id and key = 'meltdown_sites';

    if v_meltdown_duration_raw is null
       or jsonb_typeof(v_meltdown_duration_raw) <> 'number' then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    v_meltdown_duration := round((v_meltdown_duration_raw #>> '{}')::numeric)::integer;

    if v_meltdown_duration <= 0 then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    if v_sites is null or jsonb_typeof(v_sites) <> 'array' then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    if jsonb_array_length(v_sites) <> 2
       or exists (
         select 1
         from jsonb_array_elements(v_sites) as site
         where jsonb_typeof(site) <> 'object'
            or jsonb_typeof(site -> 'label') <> 'string'
            or btrim(site ->> 'label') = ''
            or jsonb_typeof(site -> 'lat') <> 'number'
            or jsonb_typeof(site -> 'lng') <> 'number'
       ) then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    v_ends_at := pg_catalog.now() + make_interval(secs => v_meltdown_duration);

    insert into public.sabotages (
      event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
    ) values (
      v_team.event_id, 'reactor', v_team.id, '{}'::uuid[],
      'active', pg_catalog.now(), v_ends_at
    )
    returning id into v_sabotage_id;

    insert into public.meltdowns (
      sabotage_id, started_at, expires_at, state, penalty_pct
    ) values (
      v_sabotage_id, pg_catalog.now(), v_ends_at, 'active', 10
    )
    returning id into v_meltdown_id;

    insert into public.meltdown_sites (meltdown_id, label, geom, qr_code, state)
    select
      v_meltdown_id,
      btrim(site ->> 'label'),
      extensions.st_point(
        (site ->> 'lng')::double precision,
        (site ->> 'lat')::double precision
      )::extensions.geography,
      upper('TO5M|' || gen_random_uuid()::text),
      'red'
    from jsonb_array_elements(v_sites) as site;

    v_payload := jsonb_build_object(
      'kind', 'meltdown.started',
      'sabotage_id', v_sabotage_id,
      'meltdown_id', v_meltdown_id,
      'imposter_team_id', v_team.id,
      'penalty_pct', 10,
      'expires_at', v_ends_at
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
      'sabotage_id', v_sabotage_id,
      'kind', 'reactor',
      'ends_at', v_ends_at
    );
  end if;

  if p_kind is null or p_kind <> 'zone_lockout' then
    raise exception 'invalid_sabotage' using errcode = 'P0001';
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
  v_meltdown_id uuid;
  v_meltdown_duration_raw jsonb;
  v_meltdown_duration integer;
  v_sites jsonb;
  v_ends_at timestamptz;
  v_payload jsonb;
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
    and state = 'active'
  limit 1;

  if found then
    raise exception 'sabotage_active' using errcode = 'P0001';
  end if;

  if p_kind = 'reactor' then
    if exists (
      select 1
      from public.meltdowns m
      join public.sabotages s on s.id = m.sabotage_id
      where s.event_id = v_team.event_id
        and m.state = 'active'
    ) then
      raise exception 'meltdown_active' using errcode = 'P0001';
    end if;

    select value into v_meltdown_duration_raw
    from public.game_config
    where event_id = v_team.event_id and key = 'meltdown_duration_s';

    select value into v_sites
    from public.game_config
    where event_id = v_team.event_id and key = 'meltdown_sites';

    if v_meltdown_duration_raw is null
       or jsonb_typeof(v_meltdown_duration_raw) <> 'number' then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    v_meltdown_duration := round((v_meltdown_duration_raw #>> '{}')::numeric)::integer;

    if v_meltdown_duration <= 0 then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    if v_sites is null or jsonb_typeof(v_sites) <> 'array' then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    if jsonb_array_length(v_sites) <> 2
       or exists (
         select 1
         from jsonb_array_elements(v_sites) as site
         where jsonb_typeof(site) <> 'object'
            or jsonb_typeof(site -> 'label') <> 'string'
            or btrim(site ->> 'label') = ''
            or jsonb_typeof(site -> 'lat') <> 'number'
            or jsonb_typeof(site -> 'lng') <> 'number'
       ) then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    v_ends_at := pg_catalog.now() + make_interval(secs => v_meltdown_duration);

    insert into public.sabotages (
      event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
    ) values (
      v_team.event_id, 'reactor', v_team.id, '{}'::uuid[],
      'active', pg_catalog.now(), v_ends_at
    )
    returning id into v_sabotage_id;

    insert into public.meltdowns (
      sabotage_id, started_at, expires_at, state, penalty_pct
    ) values (
      v_sabotage_id, pg_catalog.now(), v_ends_at, 'active', 10
    )
    returning id into v_meltdown_id;

    insert into public.meltdown_sites (meltdown_id, label, geom, qr_code, state)
    select
      v_meltdown_id,
      btrim(site ->> 'label'),
      extensions.st_point(
        (site ->> 'lng')::double precision,
        (site ->> 'lat')::double precision
      )::extensions.geography,
      upper('TO5M|' || gen_random_uuid()::text),
      'red'
    from jsonb_array_elements(v_sites) as site;

    insert into public.audit_log (actor_uid, action, payload)
    values (
      v_uid,
      'admin.inject_sabotage',
      jsonb_build_object(
        'sabotage_id', v_sabotage_id,
        'team_id', v_team.id,
        'kind', 'reactor',
        'meltdown_id', v_meltdown_id,
        'reason', p_reason
      )
    );

    v_payload := jsonb_build_object(
      'kind', 'meltdown.started',
      'sabotage_id', v_sabotage_id,
      'meltdown_id', v_meltdown_id,
      'imposter_team_id', v_team.id,
      'penalty_pct', 10,
      'expires_at', v_ends_at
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
      'sabotage_id', v_sabotage_id,
      'team_id', v_team.id,
      'kind', 'reactor',
      'ends_at', v_ends_at
    );
  end if;

  if p_kind is null or p_kind <> 'zone_lockout' then
    raise exception 'invalid_sabotage' using errcode = 'P0001';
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
  v_meltdown public.meltdowns%rowtype;
  v_payload jsonb;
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

  if v_sabotage.kind = 'reactor' then
    select * into v_meltdown
    from public.meltdowns
    where sabotage_id = v_sabotage.id
    for update;

    if not found then
      raise exception 'meltdown_not_found' using errcode = 'P0001';
    end if;

    update public.meltdowns
      set state = 'failed'
    where id = v_meltdown.id;

    update public.sabotages
      set state = 'cancelled', resolved_at = pg_catalog.now()
    where id = v_sabotage.id;

    insert into public.audit_log (actor_uid, action, payload)
    values (
      v_uid,
      'admin.cancel_sabotage',
      jsonb_build_object(
        'sabotage_id', v_sabotage.id,
        'team_id', v_sabotage.imposter_team_id,
        'kind', v_sabotage.kind,
        'meltdown_id', v_meltdown.id,
        'reason', p_reason,
        'applied', 0
      )
    );

    v_payload := jsonb_build_object(
      'kind', 'meltdown.failed',
      'meltdown_id', v_meltdown.id,
      'sabotage_id', v_sabotage.id,
      'state', 'failed',
      'penalty_pct', v_meltdown.penalty_pct,
      'applied', 0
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

    v_payload := jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled'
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

    return jsonb_build_object(
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled',
      'changed', true
    );
  end if;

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
  join public.sabotages s on s.id = m.sabotage_id
  where m.state = 'active'
    and s.event_id = v_event.id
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
