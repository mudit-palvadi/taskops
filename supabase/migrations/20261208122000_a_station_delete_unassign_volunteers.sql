-- 0052 - station deletion must be able to retire assigned volunteers
-- The original volunteer invariant required a station even for inactive rows,
-- which made deleting an assigned station fail with a check violation because
-- the FK sets staff.station_id to null. Active volunteers still require a
-- station; inactive rows may now be unassigned while an admin moves them.

alter table public.staff
  drop constraint if exists staff_volunteer_station_required;

alter table public.staff
  add constraint staff_volunteer_station_required
  check (role <> 'volunteer' or station_id is not null or active = false);

create or replace function public.guard_active_volunteer_station()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.role = 'volunteer'
     and new.active
     and new.station_id is null then
    raise exception 'staff_station_missing' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists staff_active_volunteer_station on public.staff;
create trigger staff_active_volunteer_station
before insert or update of role, active, station_id on public.staff
for each row execute function public.guard_active_volunteer_station();

create or replace function public.rpc_admin_delete_station(
  p_station_id uuid,
  p_delete_tasks boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_station public.stations%rowtype;
  v_task_ids uuid[];
  v_task_count integer := 0;
  v_volunteer_ids uuid[] := '{}'::uuid[];
  v_volunteer_count integer := 0;
begin
  perform public.assert_admin();

  select * into v_station
  from public.stations
  where id = p_station_id
  for update;

  if not found then
    raise exception 'station_not_found' using errcode = 'P0001';
  end if;

  select
    coalesce(array_agg(t.id order by t.created_at), '{}'::uuid[]),
    count(*)::integer
  into v_task_ids, v_task_count
  from public.tasks t
  where t.station_id = p_station_id;

  if v_task_count > 0 and not p_delete_tasks then
    raise exception 'station_has_tasks' using errcode = 'P0001';
  end if;

  with retired as (
    update public.staff
    set active = false,
        station_id = null
    where station_id = p_station_id
      and role = 'volunteer'
    returning id
  )
  select coalesce(array_agg(id), '{}'::uuid[]), count(*)::integer
  into v_volunteer_ids, v_volunteer_count
  from retired;

  delete from public.staff_passcodes
  where staff_id = any (v_volunteer_ids);

  begin
    if v_task_count > 0 then
      delete from public.tasks where station_id = p_station_id;
    end if;
    delete from public.stations where id = p_station_id;
  exception
    when foreign_key_violation then
      raise exception 'station_in_use' using errcode = 'P0001';
  end;

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_station.event_id,
    'ev:' || v_station.event_id::text || ':public',
    jsonb_build_object(
      'kind', 'stations.deleted',
      'station_id', v_station.id,
      'deleted_task_count', v_task_count,
      'retired_volunteer_count', v_volunteer_count
    )
  );

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.delete_station',
    jsonb_build_object(
      'station_id', v_station.id,
      'event_id', v_station.event_id,
      'name', v_station.name,
      'deleted_task_ids', to_jsonb(v_task_ids),
      'deleted_task_count', v_task_count,
      'retired_volunteer_ids', to_jsonb(v_volunteer_ids),
      'retired_volunteer_count', v_volunteer_count,
      'cascade', p_delete_tasks
    )
  );

  return jsonb_build_object(
    'station_id', v_station.id,
    'deleted_task_ids', to_jsonb(v_task_ids),
    'deleted_task_count', v_task_count,
    'retired_volunteer_ids', to_jsonb(v_volunteer_ids),
    'retired_volunteer_count', v_volunteer_count
  );
end;
$$;

revoke all on function public.rpc_admin_delete_station(uuid, boolean) from public;
revoke all on function public.rpc_admin_delete_station(uuid, boolean) from anon;
grant execute on function public.rpc_admin_delete_station(uuid, boolean) to authenticated;
