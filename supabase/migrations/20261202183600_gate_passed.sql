-- 0020 — gate pass write
-- The gate mini-game is client-side; this records the server-side unlock.

create or replace function public.rpc_gate_passed(
  p_task_id uuid,
  p_elapsed_s integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_task public.tasks%rowtype;
  v_passed timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  if p_elapsed_s is null or p_elapsed_s < 0 then
    raise exception 'invalid_elapsed' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where auth_uid = v_uid;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  select t.* into v_task
  from public.tasks t
  join public.task_reveals tr
    on tr.task_id = t.id and tr.team_id = v_team.id
  where t.id = p_task_id
    and t.event_id = v_team.event_id;

  if not found then
    raise exception 'task_not_revealed' using errcode = 'P0001';
  end if;

  if v_task.gate_id is null then
    raise exception 'gate_not_required' using errcode = 'P0001';
  end if;

  update public.task_reveals
    set gate_passed_at = coalesce(gate_passed_at, pg_catalog.now())
  where team_id = v_team.id
    and task_id = p_task_id
  returning gate_passed_at into v_passed;

  return jsonb_build_object(
    'task_id', p_task_id,
    'gate_passed_at', v_passed
  );
end;
$$;

revoke all on function public.rpc_gate_passed(uuid, integer) from public;
grant execute on function public.rpc_gate_passed(uuid, integer) to authenticated;
