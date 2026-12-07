-- Slot reset now re-spawns lootboxes so each slot gets a fresh random set
-- (or the configured fixed points). Other reset behavior is unchanged.

create or replace function public.rpc_admin_reset_slot(
  p_event_id uuid,
  p_starts_at timestamptz,
  p_starting_energy integer,
  p_confirm text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_event public.events%rowtype;
  v_slot integer;
  v_payload jsonb;
  v_archive_id uuid;
  v_teams uuid[];
  v_duration interval;
  v_payload_out jsonb;
begin
  v_uid := public.assert_admin();

  select * into v_event
  from public.events
  where id = p_event_id
  for update;

  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if p_confirm is null or btrim(p_confirm) <> v_event.name then
    raise exception 'confirm_mismatch' using errcode = 'P0001';
  end if;

  if v_event.phase = 'lobby' then
    raise exception 'slot_not_started' using errcode = 'P0001';
  end if;

  if p_starts_at is null then
    raise exception 'starts_at_required' using errcode = 'P0001';
  end if;

  if p_starting_energy is null or p_starting_energy < 0 then
    raise exception 'starting_energy_required' using errcode = 'P0001';
  end if;

  v_slot := v_event.current_slot;

  if exists (
    select 1 from public.event_slot_archives
    where event_id = p_event_id and slot_no = v_slot
  ) then
    raise exception 'slot_already_archived' using errcode = 'P0001';
  end if;

  v_payload := public.build_event_archive(p_event_id);
  v_payload := jsonb_set(v_payload, '{slot_no}', to_jsonb(v_slot), true);
  v_payload := jsonb_set(
    v_payload, '{next_starts_at}', to_jsonb(p_starts_at), true
  );
  v_payload := jsonb_set(
    v_payload, '{starting_energy}', to_jsonb(p_starting_energy), true
  );

  insert into public.event_slot_archives (
    event_id, slot_no, created_by, starts_at, starting_energy, payload
  ) values (
    p_event_id, v_slot, v_uid, p_starts_at, p_starting_energy, v_payload
  )
  returning id into v_archive_id;

  select coalesce(array_agg(id), '{}'::uuid[])
  into v_teams
  from public.teams
  where event_id = p_event_id;

  delete from public.finish_claims where team_id = any (v_teams);
  delete from public.checkins where event_id = p_event_id;
  delete from public.riddle_intervals
  where session_id in (
    select id from public.riddle_sessions where event_id = p_event_id
  );
  delete from public.riddle_sessions where event_id = p_event_id;
  delete from public.shop_purchases where team_id = any (v_teams);
  delete from public.item_uses where team_id = any (v_teams);
  delete from public.team_items where team_id = any (v_teams);
  delete from public.lootbox_claims
  where lootbox_id in (
    select id from public.lootboxes where event_id = p_event_id
  );
  delete from public.lootbox_gate_passes
  where lootbox_id in (
    select id from public.lootboxes where event_id = p_event_id
  );
  delete from public.radar_scans where team_id = any (v_teams);
  delete from public.positions where team_id = any (v_teams);
  delete from public.task_reveals where team_id = any (v_teams);
  delete from public.zone_visits where team_id = any (v_teams);
  delete from public.meltdowns
  where sabotage_id in (
    select id from public.sabotages where event_id = p_event_id
  );
  delete from public.sabotages where event_id = p_event_id;
  delete from public.zone_blackouts where event_id = p_event_id;
  delete from public.score_ledger where team_id = any (v_teams);
  delete from public.energy_ledger where team_id = any (v_teams);

  if exists (
    select 1
    from public.game_config
    where event_id = p_event_id
      and key in ('lootbox_spawn_ratio', 'lootbox_spawns')
  ) then
    delete from public.lootboxes where event_id = p_event_id;
    perform public.spawn_lootboxes(p_event_id);
  else
    update public.lootboxes
    set status = 'available'
    where event_id = p_event_id;
  end if;

  update public.teams
  set points_cached = 0,
      energy_cached = p_starting_energy,
      is_imposter = false,
      shield_until = null,
      shield_used_at = null,
      shield_used_sabotage_id = null
  where event_id = p_event_id;

  update public.tasks
  set hidden_until = null
  where event_id = p_event_id;

  update public.zones
  set blackout_until = null
  where event_id = p_event_id;

  v_duration := case
    when v_event.starts_at is not null and v_event.ends_at is not null
      then v_event.ends_at - v_event.starts_at
    else null
  end;

  update public.events
  set phase = 'lobby',
      starts_at = p_starts_at,
      ends_at = case
        when v_duration is null then null
        else p_starts_at + v_duration
      end,
      current_slot = v_slot + 1,
      updated_at = pg_catalog.now()
  where id = p_event_id;

  v_payload_out := jsonb_build_object(
    'archived_slot', v_slot,
    'next_slot', v_slot + 1,
    'archive_id', v_archive_id,
    'starts_at', p_starts_at,
    'starting_energy', p_starting_energy,
    'teams_reset', cardinality(v_teams)
  );

  insert into public.audit_log (actor_uid, action, payload)
  values (v_uid, 'admin.reset_slot', v_payload_out);

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    p_event_id,
    'ev:' || p_event_id::text || ':public',
    jsonb_build_object(
      'kind', 'slot.reset',
      'slot', v_slot + 1,
      'starts_at', p_starts_at
    )
  );

  insert into public.broadcast_outbox (event_id, topic, payload)
  select
    p_event_id,
    'ev:' || p_event_id::text || ':team:' || t.id::text,
    jsonb_build_object(
      'kind', 'slot.reset',
      'slot', v_slot + 1,
      'starts_at', p_starts_at
    )
  from public.teams t
  where t.event_id = p_event_id;

  return v_payload_out;
end;
$$;

revoke all on function public.rpc_admin_reset_slot(
  uuid, timestamptz, integer, text
) from public;
grant execute on function public.rpc_admin_reset_slot(
  uuid, timestamptz, integer, text
) to authenticated;
