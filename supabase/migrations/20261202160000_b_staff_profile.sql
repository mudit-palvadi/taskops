-- 0018 — staff profile for the web auth gate
-- Returns the caller's active staff row and station. The staff and station
-- tables stay RLS-denied; the app reads them only through this RPC.

create or replace function public.rpc_staff_me()
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_uid uuid := auth.uid();
  v_staff public.staff%rowtype;
  v_station_name text;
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

  -- A volunteer without a station cannot be scoped to a claim. The table
  -- invariant also blocks this row; this is defence in depth.
  if v_staff.role = 'volunteer' and v_staff.station_id is null then
    raise exception 'not_staff' using errcode = 'P0001';
  end if;

  if v_staff.station_id is not null then
    select s.name into v_station_name
    from public.stations s
    where s.id = v_staff.station_id;
  end if;

  return jsonb_build_object(
    'staff_id', v_staff.id,
    'role', v_staff.role,
    'display_name', v_staff.display_name,
    'station_id', v_staff.station_id,
    'station_name', v_station_name
  );
end;
$$;

revoke all on function public.rpc_staff_me() from public;
revoke all on function public.rpc_staff_me() from anon;
grant execute on function public.rpc_staff_me() to authenticated;
