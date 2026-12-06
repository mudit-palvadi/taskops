-- 0037 - admin energy corrections, matching the points correction surface.
-- The correction is a ledgered delta, audited, and broadcast on the team topic.
create or replace function public.rpc_admin_correct_energy(
  p_team_id uuid,
  p_delta integer,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_team public.teams%rowtype;
  v_energy integer;
begin
  v_uid := public.assert_admin();

  if p_delta = 0 then
    raise exception 'invalid_delta' using errcode = 'P0001';
  end if;

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where id = p_team_id;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  v_energy := v_team.energy_cached + p_delta;
  if v_energy < 0 then
    raise exception 'energy_below_zero' using errcode = 'P0001';
  end if;

  insert into public.energy_ledger (team_id, delta, reason)
  values (p_team_id, p_delta, 'admin_correction');

  update public.teams
    set energy_cached = v_energy
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.correct_energy',
    jsonb_build_object(
      'team_id', p_team_id,
      'delta', p_delta,
      'reason', p_reason,
      'team_energy', v_energy
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object(
      'kind', 'energy.changed',
      'delta', p_delta,
      'energy', v_energy
    )
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'delta', p_delta,
    'team_energy', v_energy
  );
end;
$$;

revoke all on function public.rpc_admin_correct_energy(uuid, integer, text) from public;
grant execute on function public.rpc_admin_correct_energy(uuid, integer, text) to authenticated;
