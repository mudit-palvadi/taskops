-- 0008 — one device is an operational rule, not app state
-- Teams log in with the handle the admin registered. Device binding is removed.

drop function if exists public.rpc_bind_device(text);
drop table if exists public.team_devices;
drop table if exists public.staff_devices;

create or replace function public.rpc_team_me()
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_team public.teams%rowtype;
begin
  select *
    into v_team
  from public.teams
  where auth_uid = auth.uid();

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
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

revoke all on function public.rpc_team_me() from public;
grant execute on function public.rpc_team_me() to authenticated;
