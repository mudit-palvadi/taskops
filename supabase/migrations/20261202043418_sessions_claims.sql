-- 0011 — riddle sessions, finish claims, volunteer redemption
-- The clock is the sum of server-stamped intervals. A claim is a timestamp
-- carrier; redemption is the only place a score is written.

create or replace function public.team_session_elapsed_at(
  p_session_id uuid,
  p_at timestamptz
)
returns integer
language sql
security definer
set search_path = ''
stable
as $$
  select coalesce(
    sum(
      extract(epoch from (
        least(coalesce(i.ended_at, p_at), p_at) - i.started_at
      ))
    ),
    0
  )::integer
  from public.riddle_intervals i
  where i.session_id = p_session_id
    and i.started_at < p_at;
$$;

revoke all on function public.team_session_elapsed_at(uuid, timestamptz) from public;

create or replace function public.rpc_open_riddle(p_task_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_task public.tasks%rowtype;
  v_gate_passed timestamptz;
  v_session public.riddle_sessions%rowtype;
  v_existing public.riddle_sessions%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.checkins
    where team_id = v_team.id and task_id = p_task_id
  ) then
    raise exception 'task_already_completed' using errcode = 'P0001';
  end if;

  select t.* into v_task
  from public.tasks t
  join public.task_reveals tr
    on tr.task_id = t.id and tr.team_id = v_team.id
  where t.id = p_task_id and t.event_id = v_team.event_id;

  if not found then
    raise exception 'task_not_revealed' using errcode = 'P0001';
  end if;

  select tr.gate_passed_at into v_gate_passed
  from public.task_reveals tr
  where tr.team_id = v_team.id and tr.task_id = p_task_id;

  if v_task.gate_id is not null and v_gate_passed is null then
    raise exception 'gate_required' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.riddle_sessions
  where team_id = v_team.id and state = 'active'
  limit 1;

  if found then
    if v_existing.task_id = p_task_id then
      return jsonb_build_object(
        'session_id', v_existing.id,
        'task_id', v_existing.task_id,
        'state', v_existing.state,
        'entered_at', v_existing.entered_at,
        'elapsed_seconds', public.team_session_elapsed(v_existing.id)
      );
    end if;
    raise exception 'another_session_active' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.riddle_sessions
  where team_id = v_team.id and task_id = p_task_id and state = 'paused'
  order by entered_at desc
  limit 1;

  if found then
    update public.riddle_sessions
      set state = 'active'
    where id = v_existing.id
    returning * into v_session;
  else
    insert into public.riddle_sessions (event_id, team_id, task_id, state)
    values (v_team.event_id, v_team.id, p_task_id, 'active')
    returning * into v_session;
  end if;

  insert into public.riddle_intervals (session_id) values (v_session.id);

  return jsonb_build_object(
    'session_id', v_session.id,
    'task_id', v_session.task_id,
    'state', v_session.state,
    'entered_at', v_session.entered_at,
    'elapsed_seconds', public.team_session_elapsed(v_session.id)
  );
end;
$$;

revoke all on function public.rpc_open_riddle(uuid) from public;
grant execute on function public.rpc_open_riddle(uuid) to authenticated;

create or replace function public.rpc_unlock_riddle(
  p_session_id uuid,
  p_passcode text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_session public.riddle_sessions%rowtype;
  v_hash text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select s.* into v_session
  from public.riddle_sessions s
  join public.teams t on t.id = s.team_id
  where s.id = p_session_id
    and t.auth_uid = v_uid
    and s.state = 'active';

  if not found then
    raise exception 'session_not_active' using errcode = 'P0001';
  end if;

  select e.event_passcode_hash into v_hash
  from public.events e
  where e.id = v_session.event_id;

  if v_hash is null then
    raise exception 'passcode_not_configured' using errcode = 'P0001';
  end if;

  if p_passcode is null
     or p_passcode = ''
     or extensions.crypt(p_passcode, v_hash) <> v_hash then
    raise exception 'invalid_passcode' using errcode = 'P0001';
  end if;

  update public.riddle_intervals
    set ended_at = pg_catalog.now(), closed_by = 'passcode'
  where session_id = v_session.id and ended_at is null;

  update public.finish_claims
    set voided_at = pg_catalog.now()
  where session_id = v_session.id
    and voided_at is null
    and redeemed_at is null;

  update public.riddle_sessions
    set state = 'paused'
  where id = v_session.id;

  return jsonb_build_object(
    'session_id', v_session.id,
    'state', 'paused',
    'elapsed_seconds', public.team_session_elapsed(v_session.id)
  );
end;
$$;

revoke all on function public.rpc_unlock_riddle(uuid, text) from public;
grant execute on function public.rpc_unlock_riddle(uuid, text) to authenticated;

create or replace function public.rpc_complete_task(p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_session public.riddle_sessions%rowtype;
  v_claim public.finish_claims%rowtype;
  v_code text;
  v_elapsed integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select s.* into v_session
  from public.riddle_sessions s
  join public.teams t on t.id = s.team_id
  where s.id = p_session_id
    and t.auth_uid = v_uid
    and s.state = 'active';

  if not found then
    raise exception 'session_not_active' using errcode = 'P0001';
  end if;

  update public.finish_claims
    set voided_at = pg_catalog.now()
  where session_id = v_session.id
    and voided_at is null
    and redeemed_at is null;

  v_code := upper(encode(extensions.gen_random_bytes(5), 'hex'));

  insert into public.finish_claims (code, session_id, team_id, task_id)
  values (v_code, v_session.id, v_session.team_id, v_session.task_id)
  returning * into v_claim;

  v_elapsed := public.team_session_elapsed(v_session.id);

  return jsonb_build_object(
    'claim_id', v_claim.id,
    'code', v_claim.code,
    'qr_payload', 'TO5|' || v_claim.id::text || '|' || v_session.team_id::text
      || '|' || v_session.task_id::text || '|' || v_elapsed,
    'created_at', v_claim.created_at,
    'elapsed_seconds', v_elapsed
  );
end;
$$;

revoke all on function public.rpc_complete_task(uuid) from public;
grant execute on function public.rpc_complete_task(uuid) to authenticated;

create or replace function public.rpc_cancel_claim(p_claim_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_claim public.finish_claims%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select f.* into v_claim
  from public.finish_claims f
  join public.teams t on t.id = f.team_id
  where f.id = p_claim_id and t.auth_uid = v_uid;

  if not found then
    raise exception 'claim_not_found' using errcode = 'P0001';
  end if;

  if v_claim.redeemed_at is not null then
    return jsonb_build_object('claim_id', v_claim.id, 'state', 'redeemed');
  end if;

  if v_claim.voided_at is null then
    update public.finish_claims
      set voided_at = pg_catalog.now()
    where id = v_claim.id;
  end if;

  return jsonb_build_object('claim_id', v_claim.id, 'state', 'voided');
end;
$$;

revoke all on function public.rpc_cancel_claim(uuid) from public;
grant execute on function public.rpc_cancel_claim(uuid) to authenticated;

create or replace function public.rpc_claim_lookup(p_code text)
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
  v_zone_label text;
  v_elapsed integer;
  v_state text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_staff from public.staff where auth_uid = v_uid and active;
  if not found then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;

  select * into v_claim
  from public.finish_claims
  where code = upper(trim(p_code));

  if not found then
    raise exception 'claim_not_found' using errcode = 'P0001';
  end if;

  select * into v_task from public.tasks where id = v_claim.task_id;
  select * into v_team from public.teams where id = v_claim.team_id;
  select label into v_zone_label from public.zones where id = v_task.zone_id;

  if v_staff.role = 'volunteer' and v_task.station_id <> v_staff.station_id then
    raise exception 'station_mismatch' using errcode = 'P0001';
  end if;

  v_elapsed := public.team_session_elapsed_at(v_claim.session_id, v_claim.created_at);
  v_state := case
    when v_claim.redeemed_at is not null then 'redeemed'
    when v_claim.voided_at is not null then 'voided'
    else 'live'
  end;

  return jsonb_build_object(
    'claim_id', v_claim.id,
    'state', v_state,
    'team', jsonb_build_object(
      'id', v_team.id, 'name', v_team.name, 'color', v_team.color
    ),
    'task', jsonb_build_object(
      'id', v_task.id, 'base_points', v_task.base_points, 'zone_label', v_zone_label
    ),
    'elapsed_seconds', v_elapsed
  );
end;
$$;

revoke all on function public.rpc_claim_lookup(text) from public;
grant execute on function public.rpc_claim_lookup(text) to authenticated;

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
      'team_total', v_team.points_cached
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

  insert into public.checkins (
    event_id, team_id, task_id, station_id, session_id, elapsed_seconds,
    quality, volunteer_points, base_awarded, time_mult, rush_mult
  ) values (
    v_task.event_id, v_team.id, v_task.id, v_task.station_id, v_claim.session_id,
    v_elapsed, p_quality, coalesce(p_volunteer_points, 0), v_task.base_points,
    v_time_mult, v_rush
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

    select * into v_checkin from public.checkins where id = v_checkin_id;
  end if;

  select points_cached into v_points from public.teams where id = v_team.id;

  update public.finish_claims
    set redeemed_at = pg_catalog.now(), redeemed_by = v_staff.id
  where id = v_claim.id;

  update public.riddle_sessions
    set state = 'finished', finished_at = pg_catalog.now()
  where id = v_claim.session_id;

  update public.riddle_intervals
    set ended_at = v_claim.created_at, closed_by = 'finish'
  where session_id = v_claim.session_id and ended_at is null;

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
    'team_total', v_points
  );
end;
$$;

revoke all on function public.rpc_redeem_claim(uuid, text, integer) from public;
grant execute on function public.rpc_redeem_claim(uuid, text, integer) to authenticated;
