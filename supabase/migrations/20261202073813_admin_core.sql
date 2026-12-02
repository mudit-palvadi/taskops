-- 0015 — admin core: phase control, point corrections, imposter grants
-- Every call is audited, and phase or team changes fan out through the
-- broadcast outbox so clients refresh.

create or replace function public.assert_admin()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  if not exists (
    select 1
    from public.staff
    where auth_uid = v_uid and active and role = 'admin'
  ) then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;

  return v_uid;
end;
$$;

revoke all on function public.assert_admin() from public;

create or replace function public.rpc_admin_set_phase(
  p_event_id uuid,
  p_phase public.event_phase,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_event public.events%rowtype;
begin
  v_uid := public.assert_admin();

  select * into v_event
  from public.events
  where id = p_event_id;

  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_event.phase = p_phase then
    return jsonb_build_object(
      'event_id', v_event.id,
      'phase', p_phase,
      'previous', v_event.phase,
      'changed', false
    );
  end if;

  update public.events
    set phase = p_phase, updated_at = pg_catalog.now()
  where id = p_event_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.set_phase',
    jsonb_build_object(
      'event_id', p_event_id,
      'from', v_event.phase,
      'to', p_phase,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    p_event_id,
    'ev:' || p_event_id::text || ':public',
    jsonb_build_object('kind', 'phase', 'phase', p_phase)
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  select
    p_event_id,
    'ev:' || p_event_id::text || ':team:' || t.id::text,
    jsonb_build_object('kind', 'phase', 'phase', p_phase)
  from public.teams t
  where t.event_id = p_event_id;

  return jsonb_build_object(
    'event_id', p_event_id,
    'phase', p_phase,
    'previous', v_event.phase,
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_set_phase(uuid, public.event_phase, text) from public;
grant execute on function public.rpc_admin_set_phase(uuid, public.event_phase, text) to authenticated;

create or replace function public.rpc_admin_correct_points(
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
  v_total integer;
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

  v_total := v_team.points_cached + p_delta;
  if v_total < 0 then
    raise exception 'points_below_zero' using errcode = 'P0001';
  end if;

  insert into public.score_ledger (team_id, delta, reason)
  values (p_team_id, p_delta, 'admin_correction');

  update public.teams
    set points_cached = v_total
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.correct_points',
    jsonb_build_object(
      'team_id', p_team_id,
      'delta', p_delta,
      'reason', p_reason,
      'team_total', v_total
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object('kind', 'points', 'delta', p_delta)
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'delta', p_delta,
    'team_total', v_total
  );
end;
$$;

revoke all on function public.rpc_admin_correct_points(uuid, integer, text) from public;
grant execute on function public.rpc_admin_correct_points(uuid, integer, text) to authenticated;

create or replace function public.rpc_admin_grant_imposter(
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
  where id = p_team_id;

  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  update public.teams
    set is_imposter = true
  where id = p_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.grant_imposter',
    jsonb_build_object('team_id', p_team_id, 'reason', p_reason)
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || p_team_id::text,
    jsonb_build_object('kind', 'imposter')
  );

  return jsonb_build_object(
    'team_id', p_team_id,
    'is_imposter', true,
    'changed', not v_team.is_imposter
  );
end;
$$;

revoke all on function public.rpc_admin_grant_imposter(uuid, text) from public;
grant execute on function public.rpc_admin_grant_imposter(uuid, text) to authenticated;
