-- A team that cannot reach a station volunteer needs an escape hatch: any active
-- volunteer can stop the clock so the team can try another riddle. The session
-- is paused rather than abandoned, so reopening the same riddle resumes the
-- original clock instead of resetting elapsed time. Station-scoped pauses stay
-- on rpc_unlock_riddle; this RPC intentionally drops the station check.
create or replace function public.rpc_exit_riddle(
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
  v_task public.tasks%rowtype;
  v_event public.events%rowtype;
  v_settings jsonb;
  v_attempts integer;
  v_staff_id uuid;
  v_staff_auth uuid;
  v_staff_role public.staff_role;
  v_staff_station uuid;
  v_code text;
  v_expires_at timestamptz;
  v_window_start timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select s.* into v_session
  from public.riddle_sessions s
  join public.teams t on t.id = s.team_id
  where s.id = p_session_id
    and t.auth_uid = v_uid
    and s.state = 'active'
  for update of s;

  if not found then
    raise exception 'session_not_active' using errcode = 'P0001';
  end if;

  select * into v_task from public.tasks where id = v_session.task_id;
  select * into v_event from public.events where id = v_session.event_id;
  v_settings := public.staff_passcode_settings(v_session.event_id);
  v_attempts := (v_settings ->> 'attempts')::integer;

  if public.bump_rate_limit('unlock:team:' || v_session.team_id::text) > v_attempts then
    return jsonb_build_object('error', 'rate_limited');
  end if;

  select sp.staff_id, sp.code, sp.expires_at, sp.window_start,
         st.auth_uid, st.role, st.station_id
  into v_staff_id, v_code, v_expires_at, v_window_start,
       v_staff_auth, v_staff_role, v_staff_station
  from public.staff_passcodes sp
  join public.staff st on st.id = sp.staff_id
  where sp.event_id = v_session.event_id
    and sp.code = upper(trim(p_passcode))
    and st.active
    and sp.epoch = v_event.staff_passcode_epoch
    and sp.expires_at + make_interval(secs => (v_settings ->> 'grace_s')::integer)
      >= pg_catalog.now()
  order by sp.window_start desc
  limit 1;

  if not found then
    return jsonb_build_object('error', 'invalid_passcode');
  end if;

  -- No station check: any active volunteer code can release the team.

  if public.bump_rate_limit('unlock:staff:' || v_staff_id::text) > v_attempts then
    return jsonb_build_object('error', 'rate_limited');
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

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_staff_auth,
    'riddle.exited',
    jsonb_build_object(
      'staff_id', v_staff_id,
      'staff_role', v_staff_role,
      'staff_station_id', v_staff_station,
      'team_id', v_session.team_id,
      'task_id', v_session.task_id,
      'station_id', v_task.station_id,
      'session_id', v_session.id,
      'event_id', v_session.event_id
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_session.event_id,
    'ev:' || v_session.event_id::text || ':team:' || v_session.team_id::text,
    jsonb_build_object(
      'kind', 'session.paused',
      'reason', 'exit',
      'session_id', v_session.id,
      'team_id', v_session.team_id
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_session.event_id,
    'ev:' || v_session.event_id::text || ':staff',
    jsonb_build_object(
      'kind', 'session.paused',
      'reason', 'exit',
      'session_id', v_session.id,
      'team_id', v_session.team_id,
      'task_id', v_session.task_id
    )
  );

  return jsonb_build_object(
    'session_id', v_session.id,
    'state', 'paused',
    'elapsed_seconds', public.team_session_elapsed(v_session.id)
  );
end;
$$;

revoke all on function public.rpc_exit_riddle(uuid, text) from public;
grant execute on function public.rpc_exit_riddle(uuid, text) to authenticated;
