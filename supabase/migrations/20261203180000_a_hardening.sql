-- 0027 - hardening pass for the 1A.7-1A.9 server
-- PI-28: re-read a meltdown site after the meltdown lock so a same-site race
--        returns site_already_green, not a raw unique violation.
-- PI-29: serialize reactor starts per event with an advisory lock in a
--        BEFORE INSERT trigger; a second concurrent start gets meltdown_active.
-- PI-30: the tick fails at the configured expires_at, not a hardcoded 480 s.
-- PI-31: admin force-resolve audits admin.meltdown_resolved, matching
--        admin.meltdown_failed.
-- PI-33: a zone-block cancel matches the sabotage's exact start/end window,
--        not only its zone array.
-- PI-34: validate meltdown_sites coordinates when the config is written.

create or replace function public.guard_one_active_meltdown()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.kind = 'reactor' and new.state = 'active' then
    perform pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('meltdown:' || new.event_id::text, 0)
    );

    if exists (
      select 1
      from public.meltdowns m
      join public.sabotages s on s.id = m.sabotage_id
      where s.event_id = new.event_id
        and m.state = 'active'
    ) then
      raise exception 'meltdown_active' using errcode = 'P0001';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists sabotages_guard_one_active_meltdown on public.sabotages;
create trigger sabotages_guard_one_active_meltdown
before insert on public.sabotages
for each row execute function public.guard_one_active_meltdown();

create or replace function public.validate_game_config_meltdown_sites()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_site jsonb;
begin
  if new.key = 'meltdown_sites' then
    if jsonb_typeof(new.value) <> 'array' then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    if jsonb_array_length(new.value) <> 2 then
      raise exception 'meltdown_config' using errcode = 'P0001';
    end if;

    for v_site in
      select * from jsonb_array_elements(new.value)
    loop
      if jsonb_typeof(v_site) is distinct from 'object' then
        raise exception 'meltdown_config' using errcode = 'P0001';
      end if;

      if jsonb_typeof(v_site -> 'label') is distinct from 'string'
         or btrim(v_site ->> 'label') = ''
         or jsonb_typeof(v_site -> 'lat') is distinct from 'number'
         or jsonb_typeof(v_site -> 'lng') is distinct from 'number' then
        raise exception 'meltdown_config' using errcode = 'P0001';
      end if;

      if (v_site ->> 'lat')::numeric not between -90 and 90
         or (v_site ->> 'lng')::numeric not between -180 and 180 then
        raise exception 'meltdown_config' using errcode = 'P0001';
      end if;
    end loop;
  end if;
  return new;
end;
$$;

drop trigger if exists game_config_validate_meltdown_sites on public.game_config;
create trigger game_config_validate_meltdown_sites
before insert or update on public.game_config
for each row execute function public.validate_game_config_meltdown_sites();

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
    and starts_at = v_sabotage.started_at
    and ends_at = v_sabotage.ends_at;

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
