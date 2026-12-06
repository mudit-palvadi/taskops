-- 0036 - an admin cancel also consumes the imposter power.
-- Force-resolve/fail already clears the flag through resolve_meltdown; this
-- closes the other admin exit so the marker never survives a manual cancel.
create or replace function public.rpc_admin_cancel_sabotage(
  p_sabotage_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_sabotage public.sabotages%rowtype;
  v_team public.teams%rowtype;
  v_meltdown public.meltdowns%rowtype;
  v_payload jsonb;
begin
  v_uid := public.assert_admin();

  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required' using errcode = 'P0001';
  end if;

  select * into v_sabotage from public.sabotages where id = p_sabotage_id;
  if not found then
    raise exception 'sabotage_not_found' using errcode = 'P0001';
  end if;

  if v_sabotage.state <> 'active' then
    raise exception 'sabotage_not_active' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where id = v_sabotage.imposter_team_id;

  if v_sabotage.kind = 'reactor' then
    select * into v_meltdown
    from public.meltdowns
    where sabotage_id = v_sabotage.id
    for update;

    if not found then
      raise exception 'meltdown_not_found' using errcode = 'P0001';
    end if;

    update public.meltdowns
      set state = 'failed'
    where id = v_meltdown.id;

    update public.sabotages
      set state = 'cancelled', resolved_at = pg_catalog.now()
    where id = v_sabotage.id;

    update public.teams
      set is_imposter = false
    where id = v_sabotage.imposter_team_id;

    insert into public.audit_log (actor_uid, action, payload)
    values (
      v_uid,
      'admin.cancel_sabotage',
      jsonb_build_object(
        'sabotage_id', v_sabotage.id,
        'team_id', v_sabotage.imposter_team_id,
        'kind', v_sabotage.kind,
        'meltdown_id', v_meltdown.id,
        'reason', p_reason,
        'applied', 0
      )
    );

    v_payload := jsonb_build_object(
      'kind', 'meltdown.failed',
      'meltdown_id', v_meltdown.id,
      'sabotage_id', v_sabotage.id,
      'state', 'failed',
      'penalty_pct', v_meltdown.penalty_pct,
      'applied', 0
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (v_sabotage.event_id, 'ev:' || v_sabotage.event_id::text || ':public', v_payload);

    insert into public.broadcast_outbox (event_id, topic, payload)
    select
      v_sabotage.event_id,
      'ev:' || v_sabotage.event_id::text || ':team:' || t.id::text,
      v_payload
    from public.teams t
    where t.event_id = v_sabotage.event_id;

    v_payload := jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled'
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (v_sabotage.event_id, 'ev:' || v_sabotage.event_id::text || ':public', v_payload);

    insert into public.broadcast_outbox (event_id, topic, payload)
    select
      v_sabotage.event_id,
      'ev:' || v_sabotage.event_id::text || ':team:' || t.id::text,
      v_payload
    from public.teams t
    where t.event_id = v_sabotage.event_id;

    return jsonb_build_object(
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled',
      'changed', true
    );
  end if;

  update public.sabotages
    set state = 'cancelled', resolved_at = pg_catalog.now()
  where id = v_sabotage.id;

  delete from public.zone_blackouts
  where event_id = v_sabotage.event_id
    and reason = 'sabotage'
    and zone_ids = v_sabotage.target_zone_ids
    and starts_at = v_sabotage.started_at
    and ends_at = v_sabotage.ends_at;

  update public.teams
    set is_imposter = false
  where id = v_sabotage.imposter_team_id;

  insert into public.audit_log (actor_uid, action, payload)
  values (
    v_uid,
    'admin.cancel_sabotage',
    jsonb_build_object(
      'sabotage_id', v_sabotage.id,
      'team_id', v_sabotage.imposter_team_id,
      'reason', p_reason
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':public',
    jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled'
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object(
      'kind', 'sabotage.resolved',
      'sabotage_id', v_sabotage.id,
      'state', 'cancelled'
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_sabotage.event_id,
    'ev:' || v_sabotage.event_id::text || ':public',
    jsonb_build_object('kind', 'blackout.changed')
  );

  return jsonb_build_object(
    'sabotage_id', v_sabotage.id,
    'state', 'cancelled',
    'changed', true
  );
end;
$$;

revoke all on function public.rpc_admin_cancel_sabotage(uuid, text) from public;
grant execute on function public.rpc_admin_cancel_sabotage(uuid, text) to authenticated;
