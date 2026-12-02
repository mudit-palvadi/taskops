-- 0016 — admin award void
-- Reverses a check-in's awarded total with an append-only negative ledger row.
-- The check-in stays as the audit trail; a second void is idempotent.

create or replace function public.rpc_admin_void_award(
  p_checkin_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_checkin public.checkins%rowtype;
  v_team public.teams%rowtype;
  v_award integer;
  v_existing public.score_ledger%rowtype;
  v_total integer;
begin
  v_uid := public.assert_admin();

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_checkin
  from public.checkins
  where id = p_checkin_id;

  if not found then
    raise exception 'checkin_not_found' using errcode = 'P0001';
  end if;

  select * into v_team
  from public.teams
  where id = v_checkin.team_id;

  v_award := round(
    v_checkin.base_awarded * v_checkin.time_mult * v_checkin.rush_mult
  )::integer + v_checkin.volunteer_points;

  select * into v_existing
  from public.score_ledger
  where team_id = v_checkin.team_id
    and reason = 'admin_void'
    and ref_table = 'checkins'
    and ref_id = v_checkin.id
  limit 1;

  if found then
    return jsonb_build_object(
      'checkin_id', v_checkin.id,
      'team_id', v_team.id,
      'delta', v_existing.delta,
      'team_total', v_team.points_cached,
      'changed', false
    );
  end if;

  v_total := v_team.points_cached - v_award;
  if v_total < 0 then
    raise exception 'points_below_zero' using errcode = 'P0001';
  end if;

  insert into public.score_ledger (team_id, delta, reason, ref_table, ref_id)
  values (v_checkin.team_id, -v_award, 'admin_void', 'checkins', v_checkin.id);

  update public.teams
    set points_cached = v_total
  where id = v_team.id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.void_award',
    jsonb_build_object(
      'checkin_id', v_checkin.id,
      'team_id', v_team.id,
      'delta', -v_award,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_checkin.event_id,
    'ev:' || v_checkin.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object('kind', 'points', 'delta', -v_award)
  );

  return jsonb_build_object(
    'checkin_id', v_checkin.id,
    'team_id', v_team.id,
    'delta', -v_award,
    'team_total', v_total,
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_void_award(uuid, text) from public;
grant execute on function public.rpc_admin_void_award(uuid, text) to authenticated;
