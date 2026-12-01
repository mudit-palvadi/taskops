-- 0007 — team login lookup and device binding
-- Team accounts are created by the admin; the app resolves the handle to a
-- synthetic email, signs in with a password, then binds one device.

create or replace function public.rpc_team_login_name(p_handle text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
begin
  select t.login_email
    into v_email
  from public.teams t
  where t.login_name = lower(trim(p_handle))
  limit 1;

  if v_email is null then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  return jsonb_build_object('login_email', v_email);
end;
$$;

revoke all on function public.rpc_team_login_name(text) from public;
grant execute on function public.rpc_team_login_name(text) to anon, authenticated;

create or replace function public.rpc_bind_device(p_device_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_bound text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  if p_device_id is null or length(trim(p_device_id)) = 0 then
    raise exception 'invalid_device' using errcode = 'P0001';
  end if;

  select *
    into v_team
  from public.teams
  where auth_uid = v_uid;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select d.device_id
    into v_bound
  from public.team_devices d
  where d.team_id = v_team.id;

  if v_bound is null then
    insert into public.team_devices (team_id, auth_uid, device_id)
    values (v_team.id, v_uid, p_device_id);
  elsif v_bound <> p_device_id then
    raise exception 'device_already_bound' using errcode = 'P0001';
  else
    update public.team_devices
      set last_seen = pg_catalog.now()
    where team_id = v_team.id;
  end if;

  return jsonb_build_object(
    'team_id', v_team.id,
    'name', v_team.name,
    'color', v_team.color,
    'points', v_team.points_cached,
    'energy', v_team.energy_cached,
    'is_imposter', v_team.is_imposter
  );
end;
$$;

revoke all on function public.rpc_bind_device(text) from public;
grant execute on function public.rpc_bind_device(text) to authenticated;
