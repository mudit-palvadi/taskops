-- 0033 - the radar stays in the inventory after a scan
-- A team still buys one radar, but every use now starts a fresh 30-second scan
-- without consuming the item. The team_items qty stays at one, so the purchase
-- limit and the item_not_owned guard still apply; the radar_active guard still
-- refuses a second scan while the current one is live.

create or replace function public.rpc_use_item(
  p_item_code text,
  p_target text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_event public.events%rowtype;
  v_item public.items%rowtype;
  v_existing public.item_uses%rowtype;
  v_use_id uuid;
  v_qty integer;
  v_payload jsonb;
  v_task public.tasks%rowtype;
  v_duration integer;
  v_shield_until timestamptz;
  v_hint_payload jsonb;
  v_radar_result jsonb;
  v_radar_expires timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0001';
  end if;

  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'idempotency_key_required' using errcode = 'P0001';
  end if;

  select * into v_existing
  from public.item_uses
  where idempotency_key = p_idempotency_key;

  if found then
    return v_existing.payload;
  end if;

  select * into v_event from public.events where id = v_team.event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_event.phase not in ('live', 'rush') then
    raise exception 'event_not_live' using errcode = 'P0001';
  end if;

  select * into v_item from public.items where code = p_item_code;
  if not found then
    raise exception 'item_not_found' using errcode = 'P0001';
  end if;

  -- A hint already bought for this task is returned before the qty check, so
  -- reopening the sheet does not consume another hint.
  if v_item.code = 'hint' then
    if p_target is null or btrim(p_target) = '' then
      raise exception 'task_not_found' using errcode = 'P0001';
    end if;

    select * into v_task
    from public.tasks
    where id::text = p_target and event_id = v_team.event_id;

    if not found then
      raise exception 'task_not_found' using errcode = 'P0001';
    end if;

    if v_task.hint_md is null or btrim(v_task.hint_md) = '' then
      raise exception 'hint_not_available' using errcode = 'P0001';
    end if;

    select payload into v_hint_payload
    from public.item_uses
    where team_id = v_team.id
      and item_code = 'hint'
      and payload ->> 'task_id' = v_task.id::text
    order by created_at desc
    limit 1;

    if found then
      return v_hint_payload || jsonb_build_object('already_used', true);
    end if;
  end if;

  select qty into v_qty
  from public.team_items
  where team_id = v_team.id and item_code = v_item.code
  for update;

  if coalesce(v_qty, 0) <= 0 then
    raise exception 'item_not_owned' using errcode = 'P0001';
  end if;

  if v_item.code = 'shield' then
    if v_team.shield_until is not null and v_team.shield_until > pg_catalog.now() then
      raise exception 'shield_active' using errcode = 'P0001';
    end if;

    v_duration := (v_item.config ->> 'duration_s')::integer;
    if v_duration is null or v_duration <= 0 then
      raise exception 'item_not_configured' using errcode = 'P0001';
    end if;

    v_shield_until := pg_catalog.now() + make_interval(secs => v_duration);
    v_payload := jsonb_build_object(
      'item_code', v_item.code,
      'effect', 'active',
      'shield_until', v_shield_until
    );
  elsif v_item.code = 'hint' then
    v_payload := jsonb_build_object(
      'item_code', v_item.code,
      'effect', 'hint',
      'task_id', v_task.id,
      'hint', v_task.hint_md,
      'already_used', false
    );
  elsif v_item.code = 'radar' then
    v_duration := (v_item.config ->> 'duration_s')::integer;
    if v_duration is null or v_duration <= 0 then
      raise exception 'item_not_configured' using errcode = 'P0001';
    end if;

    update public.radar_scans
      set active = false
    where team_id = v_team.id and active and expires_at <= pg_catalog.now();

    if exists (
      select 1 from public.radar_scans
      where team_id = v_team.id and active
    ) then
      raise exception 'radar_active' using errcode = 'P0001';
    end if;

    v_radar_expires := pg_catalog.now() + make_interval(secs => v_duration);

    select coalesce(jsonb_agg(
      jsonb_build_object(
        'team_id', t.id,
        'name', t.name,
        'color', t.color,
        'lat', extensions.st_y(p.geom::extensions.geometry),
        'lng', extensions.st_x(p.geom::extensions.geometry),
        'accuracy_m', p.accuracy_m,
        'updated_at', p.updated_at
      ) order by t.name
    ), '[]'::jsonb)
    into v_radar_result
    from public.teams t
    join public.positions p on p.team_id = t.id
    where t.event_id = v_team.event_id;

    v_payload := jsonb_build_object(
      'item_code', v_item.code,
      'effect', 'radar',
      'expires_at', v_radar_expires,
      'teams', v_radar_result
    );
  else
    raise exception 'item_not_supported' using errcode = 'P0001';
  end if;

  insert into public.item_uses (team_id, item_code, idempotency_key, payload)
  values (v_team.id, v_item.code, p_idempotency_key, v_payload)
  on conflict (idempotency_key) do nothing
  returning id into v_use_id;

  if v_use_id is null then
    select payload into v_hint_payload
    from public.item_uses
    where idempotency_key = p_idempotency_key;

    return v_hint_payload;
  end if;

  -- Every item except the radar is consumed on use. The radar stays owned so
  -- the team can scan again once the current 30-second window has expired.
  if v_item.code = 'radar' then
    update public.team_items
      set used_at = pg_catalog.now()
    where team_id = v_team.id and item_code = v_item.code;
  else
    update public.team_items
      set qty = qty - 1, used_at = pg_catalog.now()
    where team_id = v_team.id and item_code = v_item.code;
  end if;

  if v_item.code = 'shield' then
    update public.teams
      set shield_until = v_shield_until
    where id = v_team.id;
  end if;

  if v_item.code = 'radar' then
    insert into public.radar_scans (team_id, result, active, expires_at)
    values (v_team.id, v_radar_result, true, v_radar_expires);
  end if;

  insert into public.broadcast_outbox (event_id, topic, payload)
  values (
    v_team.event_id,
    'ev:' || v_team.event_id::text || ':team:' || v_team.id::text,
    jsonb_build_object('kind', 'energy.changed', 'item_code', v_item.code)
  );

  return v_payload;
end;
$$;

revoke all on function public.rpc_use_item(text, text, text) from public;
 grant execute on function public.rpc_use_item(text, text, text) to authenticated;
