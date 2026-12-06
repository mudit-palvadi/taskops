-- Rotating zone blackouts.
--
-- Every rotation interval (20 minutes by default) two zones are chosen
-- deterministically from the event id and rotation index, weighted toward
-- zones with tasks. The block is inserted once per rotation and broadcast on
-- the public topic. Rotation has no shield or imposter exemption: any check-in
-- inside an active rotation block is refused, and new task reveals are skipped
-- until the block ends.
alter table public.zone_blackouts
  add column if not exists rotation_index integer;

create unique index if not exists zone_blackouts_rotation_once
  on public.zone_blackouts (event_id, rotation_index)
  where reason = 'rotation';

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
    ), 2);

    if v_interval <= 0 or v_duration <= 0 or v_zone_count <= 0 then
      continue;
    end if;

    v_index := floor(
      extract(epoch from (pg_catalog.now() - v_event.starts_at)) / v_interval
    )::integer;

    if v_index < 1 then
      continue;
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
      left join public.tasks t on t.zone_id = z.id
      where z.event_id = v_event.id
      group by z.id
      order by (
        count(t.id)::bigint * 1000000
        + abs(mod(
            hashtextextended(
              v_event.id::text || ':' || v_index::text || ':' || z.id::text,
              0
            ),
            1000000
          ))
      ) desc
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

create or replace function public.reject_rotation_checkin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_zone_id uuid;
begin
  select t.zone_id into v_zone_id
  from public.tasks t
  where t.id = new.task_id;

  if v_zone_id is not null and exists (
    select 1
    from public.zone_blackouts b
    where b.event_id = new.event_id
      and b.reason = 'rotation'
      and b.starts_at <= pg_catalog.now()
      and b.ends_at > pg_catalog.now()
      and v_zone_id = any (b.zone_ids)
  ) then
    raise exception 'zone_blocked' using errcode = 'P0001';
  end if;

  return new;
end;
$$;

revoke all on function public.reject_rotation_checkin() from public;

drop trigger if exists checkins_rotation_guard on public.checkins;
create trigger checkins_rotation_guard
before insert on public.checkins
for each row execute function public.reject_rotation_checkin();

create or replace function public.skip_rotation_reveal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_zone_id uuid;
  v_event_id uuid;
begin
  select t.zone_id, t.event_id into v_zone_id, v_event_id
  from public.tasks t
  where t.id = new.task_id;

  if v_zone_id is not null and exists (
    select 1
    from public.zone_blackouts b
    where b.event_id = v_event_id
      and b.reason = 'rotation'
      and b.starts_at <= pg_catalog.now()
      and b.ends_at > pg_catalog.now()
      and v_zone_id = any (b.zone_ids)
  ) then
    return null;
  end if;

  return new;
end;
$$;

revoke all on function public.skip_rotation_reveal() from public;

drop trigger if exists task_reveals_rotation_guard on public.task_reveals;
create trigger task_reveals_rotation_guard
before insert on public.task_reveals
for each row execute function public.skip_rotation_reveal();

select cron.schedule(
  'taskops-rotation-tick',
  '* * * * *',
  $$select public.tick_rotations()$$
);
