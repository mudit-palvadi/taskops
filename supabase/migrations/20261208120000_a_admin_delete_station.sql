-- 0050 - admin station deletion
-- A station can be removed only through this RPC. A station with linked
-- riddles requires p_delete_tasks = true; that path deletes the riddles and
-- their dependent session/claim/reveal rows first, so the station delete does
-- not hit the tasks.station_id restrict foreign key.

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

  begin
    if v_task_count > 0 then
      delete from public.tasks where station_id = p_station_id;
    end if;
    delete from public.stations where id = p_station_id;
  exception
    when foreign_key_violation then
      raise exception 'station_in_use' using errcode = 'P0001';
  end;

  if v_task_count > 0 then
    insert into public.broadcast_outbox (event_id, topic, payload)
    values (
      v_station.event_id,
      'ev:' || v_station.event_id::text || ':public',
      jsonb_build_object(
        'kind', 'stations.deleted',
        'station_id', v_station.id,
        'deleted_task_count', v_task_count
      )
    );
  end if;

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
      'cascade', p_delete_tasks
    )
  );

  return jsonb_build_object(
    'station_id', v_station.id,
    'deleted_task_ids', to_jsonb(v_task_ids),
    'deleted_task_count', v_task_count
  );
end;
$$;

revoke all on function public.rpc_admin_delete_station(uuid, boolean) from public;
revoke all on function public.rpc_admin_delete_station(uuid, boolean) from anon;
grant execute on function public.rpc_admin_delete_station(uuid, boolean) to authenticated;
