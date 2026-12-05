-- 0034 — admin console reads and staff/station management
-- Admin-only station, staff, zone, and sabotage lists plus the station and
-- volunteer mutations the console needs. Every mutation is audited. Staff
-- passwords live in auth only; these payloads never carry one.

create or replace function public.rpc_admin_stations(p_event_id uuid)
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
      'id', s.id,
      'name', s.name,
      'lat', extensions.st_y(s.geom::extensions.geometry),
      'lng', extensions.st_x(s.geom::extensions.geometry),
      'task_id', task.id,
      'riddle_md', task.riddle_md,
      'zone_label', z.label,
      'volunteer_count', (
        select count(*)::integer
        from public.staff st
        where st.station_id = s.id
          and st.role = 'volunteer'
          and st.active
      )
    ) order by s.name)
    from public.stations s
    left join lateral (
      select t.id, t.riddle_md, t.zone_id
      from public.tasks t
      where t.station_id = s.id
      order by t.created_at
      limit 1
    ) task on true
    left join public.zones z on z.id = task.zone_id
    where s.event_id = p_event_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_stations(uuid) from public;
revoke all on function public.rpc_admin_stations(uuid) from anon;
grant execute on function public.rpc_admin_stations(uuid) to authenticated;

create or replace function public.rpc_admin_create_station(
  p_event_id uuid,
  p_name text,
  p_lat double precision,
  p_lng double precision
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_name text := btrim(coalesce(p_name, ''));
  v_station_id uuid;
begin
  v_uid := public.assert_admin();

  if not exists (select 1 from public.events where id = p_event_id) then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_name = '' then
    raise exception 'invalid_name' using errcode = 'P0001';
  end if;

  if p_lat is null or p_lat < -90 or p_lat > 90 then
    raise exception 'invalid_latitude' using errcode = 'P0001';
  end if;

  if p_lng is null or p_lng < -180 or p_lng > 180 then
    raise exception 'invalid_longitude' using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.stations s
    where s.event_id = p_event_id
      and lower(s.name) = lower(v_name)
  ) then
    raise exception 'station_exists' using errcode = 'P0001';
  end if;

  begin
    insert into public.stations (event_id, name, geom)
    values (
      p_event_id,
      v_name,
      extensions.st_point(p_lng, p_lat)::extensions.geography
    )
    returning id into v_station_id;
  exception
    when unique_violation then
      raise exception 'station_exists' using errcode = 'P0001';
  end;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.create_station',
    jsonb_build_object(
      'station_id', v_station_id,
      'event_id', p_event_id,
      'name', v_name,
      'lat', p_lat,
      'lng', p_lng
    )
  );

  return jsonb_build_object(
    'id', v_station_id,
    'event_id', p_event_id,
    'name', v_name,
    'lat', p_lat,
    'lng', p_lng
  );
end;
$$;

revoke all on function public.rpc_admin_create_station(uuid, text, double precision, double precision) from public;
revoke all on function public.rpc_admin_create_station(uuid, text, double precision, double precision) from anon;
grant execute on function public.rpc_admin_create_station(uuid, text, double precision, double precision) to authenticated;

create or replace function public.rpc_admin_update_station(
  p_station_id uuid,
  p_name text,
  p_lat double precision,
  p_lng double precision
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_station public.stations%rowtype;
  v_name text := btrim(coalesce(p_name, ''));
begin
  v_uid := public.assert_admin();

  select * into v_station
  from public.stations
  where id = p_station_id;

  if not found then
    raise exception 'station_not_found' using errcode = 'P0001';
  end if;

  if v_name = '' then
    raise exception 'invalid_name' using errcode = 'P0001';
  end if;

  if p_lat is null or p_lat < -90 or p_lat > 90 then
    raise exception 'invalid_latitude' using errcode = 'P0001';
  end if;

  if p_lng is null or p_lng < -180 or p_lng > 180 then
    raise exception 'invalid_longitude' using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.stations s
    where s.event_id = v_station.event_id
      and s.id <> v_station.id
      and lower(s.name) = lower(v_name)
  ) then
    raise exception 'station_exists' using errcode = 'P0001';
  end if;

  begin
    update public.stations
      set name = v_name,
          geom = extensions.st_point(p_lng, p_lat)::extensions.geography
    where id = v_station.id;
  exception
    when unique_violation then
      raise exception 'station_exists' using errcode = 'P0001';
  end;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.update_station',
    jsonb_build_object(
      'station_id', v_station.id,
      'event_id', v_station.event_id,
      'previous_name', v_station.name,
      'name', v_name,
      'lat', p_lat,
      'lng', p_lng
    )
  );

  return jsonb_build_object(
    'id', v_station.id,
    'event_id', v_station.event_id,
    'name', v_name,
    'lat', p_lat,
    'lng', p_lng
  );
end;
$$;

revoke all on function public.rpc_admin_update_station(uuid, text, double precision, double precision) from public;
revoke all on function public.rpc_admin_update_station(uuid, text, double precision, double precision) from anon;
grant execute on function public.rpc_admin_update_station(uuid, text, double precision, double precision) to authenticated;

create or replace function public.rpc_admin_staff(p_event_id uuid)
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
      'id', s.id,
      'auth_uid', s.auth_uid,
      'email', u.email,
      'display_name', s.display_name,
      'role', s.role,
      'station_id', s.station_id,
      'station_name', st.name,
      'active', s.active,
      'created_at', s.created_at
    ) order by
      case when s.role = 'admin' then 0 else 1 end,
      s.display_name)
    from public.staff s
    join auth.users u on u.id = s.auth_uid
    left join public.stations st on st.id = s.station_id
    where s.role = 'admin'
      or st.event_id = p_event_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_staff(uuid) from public;
revoke all on function public.rpc_admin_staff(uuid) from anon;
grant execute on function public.rpc_admin_staff(uuid) to authenticated;

create or replace function public.rpc_admin_assign_station(
  p_staff_id uuid,
  p_station_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_staff public.staff%rowtype;
  v_station public.stations%rowtype;
  v_event_id uuid;
begin
  v_uid := public.assert_admin();

  select * into v_staff
  from public.staff
  where id = p_staff_id;

  if not found then
    raise exception 'staff_not_found' using errcode = 'P0001';
  end if;

  if v_staff.role <> 'volunteer' then
    raise exception 'staff_not_volunteer' using errcode = 'P0001';
  end if;

  select * into v_station
  from public.stations
  where id = p_station_id;

  if not found then
    raise exception 'station_not_found' using errcode = 'P0001';
  end if;

  select st.event_id into v_event_id
  from public.stations st
  where st.id = v_staff.station_id;

  if v_event_id is null then
    raise exception 'staff_station_missing' using errcode = 'P0001';
  end if;

  if v_station.event_id <> v_event_id then
    raise exception 'station_event_mismatch' using errcode = 'P0001';
  end if;

  update public.staff
    set station_id = v_station.id
  where id = v_staff.id;

  -- A code is scoped to the station it was issued for. Moving the volunteer
  -- must invalidate the old code before the next rotation.
  delete from public.staff_passcodes
  where staff_id = v_staff.id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.assign_station',
    jsonb_build_object(
      'staff_id', v_staff.id,
      'event_id', v_event_id,
      'from_station_id', v_staff.station_id,
      'to_station_id', v_station.id
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_event_id,
    'ev:' || v_event_id::text || ':staff',
    jsonb_build_object(
      'kind', 'staff.updated',
      'staff_id', v_staff.id,
      'station_id', v_station.id,
      'active', v_staff.active
    )
  );

  return jsonb_build_object(
    'staff_id', v_staff.id,
    'station_id', v_station.id,
    'station_name', v_station.name,
    'changed', v_staff.station_id is distinct from v_station.id
  );
end;
$$;

revoke all on function public.rpc_admin_assign_station(uuid, uuid) from public;
revoke all on function public.rpc_admin_assign_station(uuid, uuid) from anon;
grant execute on function public.rpc_admin_assign_station(uuid, uuid) to authenticated;

create or replace function public.rpc_admin_set_staff_active(
  p_staff_id uuid,
  p_active boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_staff public.staff%rowtype;
  v_event_id uuid;
  v_active_admins integer;
begin
  v_uid := public.assert_admin();

  if p_active is null then
    raise exception 'invalid_active' using errcode = 'P0001';
  end if;

  select * into v_staff
  from public.staff
  where id = p_staff_id;

  if not found then
    raise exception 'staff_not_found' using errcode = 'P0001';
  end if;

  if v_staff.active = p_active then
    return jsonb_build_object(
      'staff_id', v_staff.id,
      'active', v_staff.active,
      'changed', false
    );
  end if;

  if not p_active and v_staff.role = 'admin' then
    select count(*)::integer into v_active_admins
    from public.staff
    where role = 'admin' and active;

    if v_active_admins <= 1 then
      raise exception 'last_admin' using errcode = 'P0001';
    end if;
  end if;

  update public.staff
    set active = p_active
  where id = v_staff.id;

  if not p_active then
    delete from public.staff_passcodes
    where staff_id = v_staff.id;
  end if;

  if v_staff.station_id is not null then
    select st.event_id into v_event_id
    from public.stations st
    where st.id = v_staff.station_id;
  else
    select e.id into v_event_id
    from public.events e
    order by e.starts_at desc nulls last
    limit 1;
  end if;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.set_staff_active',
    jsonb_build_object(
      'staff_id', v_staff.id,
      'role', v_staff.role,
      'active', p_active,
      'event_id', v_event_id
    )
  );

  if v_event_id is not null then
    insert into public.broadcast_outbox (event_id, topic, payload)
    values (
      v_event_id,
      'ev:' || v_event_id::text || ':staff',
      jsonb_build_object(
        'kind', 'staff.updated',
        'staff_id', v_staff.id,
        'station_id', v_staff.station_id,
        'active', p_active
      )
    );
  end if;

  return jsonb_build_object(
    'staff_id', v_staff.id,
    'active', p_active,
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_set_staff_active(uuid, boolean) from public;
revoke all on function public.rpc_admin_set_staff_active(uuid, boolean) from anon;
grant execute on function public.rpc_admin_set_staff_active(uuid, boolean) to authenticated;

create or replace function public.rpc_admin_zones(p_event_id uuid)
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
      'id', z.id,
      'label', z.label,
      'q', z.q,
      'r', z.r,
      'blackout_until', z.blackout_until
    ) order by z.label)
    from public.zones z
    where z.event_id = p_event_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_zones(uuid) from public;
revoke all on function public.rpc_admin_zones(uuid) from anon;
grant execute on function public.rpc_admin_zones(uuid) to authenticated;

create or replace function public.rpc_admin_sabotages(p_event_id uuid)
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
      'id', s.id,
      'imposter_team_id', s.imposter_team_id,
      'team_name', t.name,
      'kind', s.kind,
      'state', s.state,
      'started_at', s.started_at,
      'ends_at', s.ends_at,
      'resolved_at', s.resolved_at,
      'target_zone_ids', s.target_zone_ids,
      'meltdown_id', m.id,
      'meltdown_state', m.state
    ) order by
      case when s.state = 'active' then 0 else 1 end,
      s.started_at desc)
    from (
      select *
      from public.sabotages
      where event_id = p_event_id
      order by
        case when state = 'active' then 0 else 1 end,
        started_at desc
      limit 50
    ) s
    join public.teams t on t.id = s.imposter_team_id
    left join public.meltdowns m on m.sabotage_id = s.id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.rpc_admin_sabotages(uuid) from public;
revoke all on function public.rpc_admin_sabotages(uuid) from anon;
grant execute on function public.rpc_admin_sabotages(uuid) to authenticated;
