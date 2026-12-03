-- 0023 — per-volunteer rotating staff passcode
-- Codes are server-generated, event-scoped, and stored per active staff member.
-- A volunteer code is accepted only at the volunteer's station; an admin code is
-- accepted at any station. A pause is audited against the code owner.
--
-- The 5-minute interval is fixed in PRD.md §6. The code format, grace, and rate
-- limit are open in PRD.md §8; the demo seed sets test placeholders. The
-- functions fail with `passcode_not_configured` until the event has all four
-- game_config keys.

alter table public.events
  add column staff_passcode_epoch integer not null default 0;

create table public.staff_passcodes (
  staff_id uuid not null references public.staff (id) on delete cascade,
  event_id uuid not null references public.events (id) on delete cascade,
  code text not null,
  window_start timestamptz not null,
  expires_at timestamptz not null,
  epoch integer not null,
  created_at timestamptz not null default now(),
  primary key (staff_id, window_start)
);
create unique index staff_passcodes_event_code_idx
  on public.staff_passcodes (event_id, code);
create index staff_passcodes_event_window_idx
  on public.staff_passcodes (event_id, window_start);
alter table public.staff_passcodes enable row level security;

create or replace function public.staff_passcode_settings(p_event_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_interval integer;
  v_digits integer;
  v_grace integer;
  v_attempts integer;
begin
  select (value #>> '{}')::integer into v_interval
  from public.game_config
  where event_id = p_event_id and key = 'staff_passcode_interval_s';

  select (value #>> '{}')::integer into v_digits
  from public.game_config
  where event_id = p_event_id and key = 'staff_passcode_digits';

  select (value #>> '{}')::integer into v_grace
  from public.game_config
  where event_id = p_event_id and key = 'staff_passcode_grace_s';

  select (value #>> '{}')::integer into v_attempts
  from public.game_config
  where event_id = p_event_id and key = 'staff_passcode_attempts_per_minute';

  if v_interval is null or v_interval <= 0
     or v_digits is null or v_digits < 4 or v_digits > 12
     or v_grace is null or v_grace < 0
     or v_attempts is null or v_attempts <= 0 then
    raise exception 'passcode_not_configured' using errcode = 'P0001';
  end if;

  return jsonb_build_object(
    'interval_s', v_interval,
    'digits', v_digits,
    'grace_s', v_grace,
    'attempts', v_attempts
  );
end;
$$;

revoke all on function public.staff_passcode_settings(uuid) from public;

create or replace function public.ensure_staff_passcodes(p_event_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event public.events%rowtype;
  v_settings jsonb;
  v_interval integer;
  v_digits integer;
  v_grace integer;
  v_window timestamptz;
  v_staff record;
  v_code text;
  v_rows integer;
  v_inserted boolean := false;
begin
  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  v_settings := public.staff_passcode_settings(p_event_id);
  v_interval := (v_settings ->> 'interval_s')::integer;
  v_digits := (v_settings ->> 'digits')::integer;
  v_grace := (v_settings ->> 'grace_s')::integer;
  v_window := to_timestamp(
    floor(extract(epoch from pg_catalog.now()) / v_interval) * v_interval
  );

  delete from public.staff_passcodes
  where event_id = p_event_id
    and (
      expires_at + make_interval(secs => v_grace) < pg_catalog.now()
      or epoch <> v_event.staff_passcode_epoch
    );

  for v_staff in
    select s.id
    from public.staff s
    where s.active
      and (
        s.role = 'admin'
        or exists (
          select 1
          from public.stations st
          where st.id = s.station_id and st.event_id = p_event_id
        )
      )
  loop
    if not exists (
      select 1
      from public.staff_passcodes
      where staff_id = v_staff.id and window_start = v_window
    ) then
      loop
        v_code := lpad(
          (floor(random() * (10 ^ v_digits)))::bigint::text,
          v_digits,
          '0'
        );
        exit when not exists (
          select 1
          from public.staff_passcodes
          where event_id = p_event_id and code = v_code
        );
      end loop;

      insert into public.staff_passcodes (
        staff_id, event_id, code, window_start, expires_at, epoch
      ) values (
        v_staff.id,
        p_event_id,
        v_code,
        v_window,
        v_window + make_interval(secs => v_interval),
        v_event.staff_passcode_epoch
      )
      on conflict (staff_id, window_start) do nothing;

      get diagnostics v_rows = row_count;
      if v_rows > 0 then
        v_inserted := true;
      end if;
    end if;
  end loop;

  return v_inserted;
end;
$$;

revoke all on function public.ensure_staff_passcodes(uuid) from public;

create or replace function public.bump_rate_limit(p_key text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_window timestamptz := date_trunc('minute', pg_catalog.now());
  v_count integer;
begin
  insert into public.rate_limits (key, window_start, count)
  values (p_key, v_window, 1)
  on conflict (key, window_start)
    do update set count = public.rate_limits.count + 1
  returning count into v_count;

  return v_count;
end;
$$;

revoke all on function public.bump_rate_limit(text) from public;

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
    select st.event_id into v_event_id
    from public.stations st
    where st.id = v_staff.station_id;

    if v_event_id is null then
      raise exception 'not_staff' using errcode = 'P0001';
    end if;
  else
    select e.id into v_event_id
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
    'interval_seconds', (v_settings ->> 'interval_s')::integer
  );
end;
$$;

revoke all on function public.rpc_staff_passcode() from public;
grant execute on function public.rpc_staff_passcode() to authenticated;

create or replace function public.rpc_admin_rotate_passcode()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_event public.events%rowtype;
  v_settings jsonb;
begin
  v_uid := public.assert_admin();

  select * into v_event
  from public.events
  where phase in ('lobby', 'live', 'rush', 'paused')
  order by starts_at desc nulls last
  limit 1;

  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  update public.events
    set staff_passcode_epoch = staff_passcode_epoch + 1,
        updated_at = pg_catalog.now()
  where id = v_event.id
  returning * into v_event;

  delete from public.staff_passcodes where event_id = v_event.id;
  perform public.ensure_staff_passcodes(v_event.id);
  v_settings := public.staff_passcode_settings(v_event.id);

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.rotate_passcode',
    jsonb_build_object(
      'event_id', v_event.id,
      'epoch', v_event.staff_passcode_epoch
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_event.id,
    'ev:' || v_event.id::text || ':staff',
    jsonb_build_object(
      'kind', 'passcode.rotated',
      'rotated_at', pg_catalog.now(),
      'epoch', v_event.staff_passcode_epoch
    )
  );

  return jsonb_build_object(
    'event_id', v_event.id,
    'rotated_at', pg_catalog.now(),
    'epoch', v_event.staff_passcode_epoch,
    'interval_seconds', (v_settings ->> 'interval_s')::integer
  );
end;
$$;

revoke all on function public.rpc_admin_rotate_passcode() from public;
grant execute on function public.rpc_admin_rotate_passcode() to authenticated;

create or replace function public.rotate_staff_passcodes()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event record;
  v_rotated integer := 0;
begin
  for v_event in
    select id
    from public.events
    where phase in ('live', 'rush')
  loop
    if public.ensure_staff_passcodes(v_event.id) then
      insert into public.broadcast_outbox (event_id, topic, payload)
      values (
        v_event.id,
        'ev:' || v_event.id::text || ':staff',
        jsonb_build_object(
          'kind', 'passcode.rotated',
          'rotated_at', pg_catalog.now()
        )
      );
      v_rotated := v_rotated + 1;
    end if;
  end loop;

  return v_rotated;
end;
$$;

revoke all on function public.rotate_staff_passcodes() from public;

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
    and s.state = 'active';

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

  if v_staff_role = 'volunteer'
     and v_staff_station is distinct from v_task.station_id then
    return jsonb_build_object('error', 'station_mismatch');
  end if;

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
    'riddle.paused',
    jsonb_build_object(
      'staff_id', v_staff_id,
      'staff_role', v_staff_role,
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

revoke all on function public.rpc_unlock_riddle(uuid, text) from public;
grant execute on function public.rpc_unlock_riddle(uuid, text) to authenticated;

select cron.schedule(
  'taskops-rotate-passcodes',
  '* * * * *',
  $$select public.rotate_staff_passcodes()$$
);
