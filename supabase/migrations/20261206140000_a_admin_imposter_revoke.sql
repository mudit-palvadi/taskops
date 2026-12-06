-- 0035 - let an admin remove the imposter power.
-- The power is a one-shot ability: it is normally cleared by the zone-block
-- expiry or by a meltdown resolving/failing. This RPC is the manual override
-- for a mis-granted team. An active sabotage must be cancelled first so the
-- effect and the marker cannot disagree.
create or replace function public.rpc_admin_revoke_imposter(
  p_team_id uuid,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_team public.teams%rowtype;
begin
  v_uid := public.assert_admin();

  select * into v_team
  from public.teams
  where id = p_team_id
  for update;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if not v_team.is_imposter then
    return jsonb_build_object(
      'team_id', p_team_id,
      'is_imposter', false,
      'changed', false
    );
  end if;

  if exists (
    select 1
    from public.sabotages
    where imposter_team_id = p_team_id
      and state = 'active'
  ) then
    raise exception 'sabotage_active' using errcode = 'P0001';
  end if;

  update public.teams
    set is_imposter = false
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.revoke_imposter',
    jsonb_build_object('team_id', p_team_id, 'reason', p_reason)
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object(
      'kind', 'imposter',
      'is_imposter', false
    )
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'is_imposter', false,
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_revoke_imposter(uuid, text) from public;
grant execute on function public.rpc_admin_revoke_imposter(uuid, text) to authenticated;
