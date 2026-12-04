-- Staff claim scoring from the finish QR and safer redeem inputs.
--
-- The finish QR carries the claim id, while the typed path carries the short
-- claim code. Lookup accepts either but never both. The pre-score display also
-- needs the current multipliers and event phase, which are returned here.
--
-- Redeem now rejects negative or absurd volunteer points and over-long quality
-- text. The replay branch runs before the zone-block guard so retrying an
-- already-redeemed claim cannot fail because a sabotage started in between.

drop function if exists public.rpc_claim_lookup(text);

create function public.rpc_claim_lookup(
  p_code text default null,
  p_claim_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_uid uuid := auth.uid();
  v_staff public.staff%rowtype;
  v_claim public.finish_claims%rowtype;
  v_task public.tasks%rowtype;
  v_team public.teams%rowtype;
  v_event public.events%rowtype;
  v_zone_label text;
  v_elapsed integer;
  v_state text;
  v_time_mult numeric(5, 4);
  v_rush numeric(5, 4);
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_staff from public.staff where auth_uid = v_uid and active;
  if not found then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;

  if (p_code is null) = (p_claim_id is null) then
    raise exception 'invalid_input' using errcode = 'P0001';
  end if;

  if p_claim_id is not null then
    select * into v_claim from public.finish_claims where id = p_claim_id;
  else
    select * into v_claim
    from public.finish_claims
    where code = upper(trim(p_code));
  end if;

  if not found then
    raise exception 'claim_not_found' using errcode = 'P0001';
  end if;

  select * into v_task from public.tasks where id = v_claim.task_id;
  select * into v_team from public.teams where id = v_claim.team_id;
  select * into v_event from public.events where id = v_task.event_id;
  select label into v_zone_label from public.zones where id = v_task.zone_id;

  if v_staff.role = 'volunteer' and v_task.station_id <> v_staff.station_id then
    raise exception 'station_mismatch' using errcode = 'P0001';
  end if;

  v_elapsed := public.team_session_elapsed_at(v_claim.session_id, v_claim.created_at);
  v_time_mult := greatest(
    0.5::numeric,
    1.0::numeric - 0.10::numeric * floor(v_elapsed::numeric / 300.0)
  )::numeric(5, 4);
  v_rush := case when v_event.phase = 'rush' then 1.5::numeric else 1.0::numeric end;

  v_state := case
    when v_claim.redeemed_at is not null then 'redeemed'
    when v_claim.voided_at is not null then 'voided'
    else 'live'
  end;

  return jsonb_build_object(
    'claim_id', v_claim.id,
    'state', v_state,
    'event_id', v_event.id,
    'event_phase', v_event.phase,
    'team', jsonb_build_object(
      'id', v_team.id, 'name', v_team.name, 'color', v_team.color
    ),
    'task', jsonb_build_object(
      'id', v_task.id, 'base_points', v_task.base_points, 'zone_label', v_zone_label
    ),
    'elapsed_seconds', v_elapsed,
    'time_mult', v_time_mult,
    'rush_mult', v_rush,
    'projected_total', round(v_task.base_points * v_time_mult * v_rush)::integer
  );
end;
$$;

revoke all on function public.rpc_claim_lookup(text, uuid) from public;
grant execute on function public.rpc_claim_lookup(text, uuid) to authenticated;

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
grant execute on function public.rpc_redeem_claim(uuid, text, integer) to authenticated;


drop function if exists public.rpc_admin_set_phase(uuid, public.event_phase, text);

create function public.rpc_admin_set_phase(
  p_event_id uuid,
  p_phase public.event_phase,
  p_reason text default null,
  p_expected_phase public.event_phase default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_event public.events%rowtype;
begin
  v_uid := public.assert_admin();

  select * into v_event
  from public.events
  where id = p_event_id
  for update;

  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if p_expected_phase is not null and v_event.phase <> p_expected_phase then
    raise exception 'phase_changed' using errcode = 'P0001';
  end if;

  if v_event.phase = p_phase then
    return jsonb_build_object(
      'event_id', v_event.id,
      'phase', p_phase,
      'previous', v_event.phase,
      'changed', false
    );
  end if;

  update public.events
    set phase = p_phase, updated_at = pg_catalog.now()
  where id = p_event_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.set_phase',
    jsonb_build_object(
      'event_id', p_event_id,
      'from', v_event.phase,
      'to', p_phase,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    p_event_id,
    'ev:' || p_event_id::text || ':public',
    jsonb_build_object('kind', 'phase', 'phase', p_phase)
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  select
    p_event_id,
    'ev:' || p_event_id::text || ':team:' || t.id::text,
    jsonb_build_object('kind', 'phase', 'phase', p_phase)
  from public.teams t
  where t.event_id = p_event_id;

  return jsonb_build_object(
    'event_id', p_event_id,
    'phase', p_phase,
    'previous', v_event.phase,
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_set_phase(
  uuid, public.event_phase, text, public.event_phase
) from public;
grant execute on function public.rpc_admin_set_phase(
  uuid, public.event_phase, text, public.event_phase
) to authenticated;

create or replace function public.rpc_staff_passcode()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_staff public.staff%rowtype;
  v_event_id uuid;
  v_event_name text;
  v_settings jsonb;
  v_code text;
  v_expires_at timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_staff
  from public.staff
  where auth_uid = v_uid and active;

  if not found then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;

  if v_staff.role = 'volunteer' then
    select st.event_id, e.name into v_event_id, v_event_name
    from public.stations st
    join public.events e on e.id = st.event_id
    where st.id = v_staff.station_id;

    if v_event_id is null then
      raise exception 'not_staff' using errcode = 'P0001';
    end if;
  else
    select e.id, e.name into v_event_id, v_event_name
    from public.events e
    where e.phase in ('lobby', 'live', 'rush', 'paused')
    order by e.starts_at desc nulls last
    limit 1;

    if v_event_id is null then
      raise exception 'event_not_found' using errcode = 'P0001';
    end if;
  end if;

  perform public.ensure_staff_passcodes(v_event_id);
  v_settings := public.staff_passcode_settings(v_event_id);

  select code, expires_at into v_code, v_expires_at
  from public.staff_passcodes
  where staff_id = v_staff.id and event_id = v_event_id
  order by window_start desc
  limit 1;

  if not found then
    raise exception 'passcode_not_configured' using errcode = 'P0001';
  end if;

  return jsonb_build_object(
    'code', v_code,
    'expires_at', v_expires_at,
    'server_time', pg_catalog.now(),
    'interval_seconds', (v_settings ->> 'interval_s')::integer,
    'event_id', v_event_id,
    'event_name', v_event_name
  );
end;
$$;

revoke all on function public.rpc_staff_passcode() from public;
grant execute on function public.rpc_staff_passcode() to authenticated;
