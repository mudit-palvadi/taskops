-- Rotations now block a random 4–5 zones. The count is deterministic from the
-- event id and rotation index so every client agrees; `rotation_zone_count`
-- remains the enable/max switch (0 pauses rotations, 5 gives 4 or 5).
create or replace function public.tick_rotations()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event public.events%rowtype;
  v_interval integer;
  v_duration integer;
  v_zone_count integer;
  v_index integer;
  v_slot_start timestamptz;
  v_slot_end timestamptz;
  v_zone_ids uuid[];
  v_inserted uuid;
  v_changed integer := 0;
begin
  for v_event in
    select *
    from public.events
    where phase in ('live', 'rush')
      and starts_at is not null
    for update
  loop
    v_interval := coalesce((
      select (value #>> '{}')::integer
      from public.game_config
      where event_id = v_event.id and key = 'rotation_interval_s'
    ), 1200);
    v_duration := coalesce((
      select (value #>> '{}')::integer
      from public.game_config
      where event_id = v_event.id and key = 'rotation_duration_s'
    ), 180);
    v_zone_count := coalesce((
      select (value #>> '{}')::integer
      from public.game_config
      where event_id = v_event.id and key = 'rotation_zone_count'
    ), 5);

    if v_interval <= 0 or v_duration <= 0 or v_zone_count <= 0 then
      continue;
    end if;

    v_index := floor(
      extract(epoch from (pg_catalog.now() - v_event.starts_at)) / v_interval
    )::integer;

    if v_index < 1 then
      continue;
    end if;

    if v_zone_count >= 5 then
      v_zone_count := 4 + abs(mod(
        hashtextextended(
          v_event.id::text || ':' || v_index::text || ':count',
          0
        ),
        2
      ))::integer;
    end if;

    v_slot_start := v_event.starts_at + make_interval(secs => v_index * v_interval);
    v_slot_end := v_slot_start + make_interval(secs => v_duration);

    if pg_catalog.now() < v_slot_start or pg_catalog.now() >= v_slot_end then
      continue;
    end if;

    if exists (
      select 1
      from public.zone_blackouts
      where event_id = v_event.id
        and reason = 'rotation'
        and rotation_index = v_index
    ) then
      continue;
    end if;

    select array_agg(z.id)
    into v_zone_ids
    from (
      select z.id
      from public.zones z
      where z.event_id = v_event.id
      order by abs(mod(
        hashtextextended(
          v_event.id::text || ':' || v_index::text || ':' || z.id::text,
          0
        ),
        1000000
      )) desc
      limit v_zone_count
    ) z;

    if v_zone_ids is null or cardinality(v_zone_ids) = 0 then
      continue;
    end if;

    insert into public.zone_blackouts (
      event_id, zone_ids, starts_at, ends_at, reason, rotation_index
    ) values (
      v_event.id, v_zone_ids, v_slot_start, v_slot_end, 'rotation', v_index
    )
    on conflict (event_id, rotation_index) where reason = 'rotation'
    do nothing
    returning id into v_inserted;

    if v_inserted is not null then
      insert into public.broadcast_outbox (event_id, topic, payload)
      values (
        v_event.id,
        'ev:' || v_event.id::text || ':public',
        jsonb_build_object(
          'kind', 'blackout.changed',
          'reason', 'rotation',
          'rotation_index', v_index,
          'starts_at', v_slot_start,
          'ends_at', v_slot_end,
          'zone_ids', to_jsonb(v_zone_ids)
        )
      );

      v_changed := v_changed + 1;
    end if;
  end loop;

  return v_changed;
end;
$$;

revoke all on function public.tick_rotations() from public;
