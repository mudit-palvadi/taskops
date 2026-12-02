-- 0018 — scheduled event phases
-- pg_cron advances lobby → live → rush → frozen from starts_at/ends_at.
-- Published stays admin-only. Every transition is audited and broadcast.

create extension if not exists pg_cron;

create or replace function public.advance_event_phases(
  p_rush_minutes integer default 30
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event public.events%rowtype;
  v_next public.event_phase;
  v_count integer := 0;
begin
  if p_rush_minutes is null or p_rush_minutes <= 0 then
    raise exception 'invalid_rush_window' using errcode = 'P0001';
  end if;

  for v_event in
    select *
    from public.events
    where phase in ('lobby', 'live', 'rush')
    order by id
    for update
  loop
    v_next := null;

    if v_event.phase = 'lobby' then
      if v_event.starts_at is not null
        and v_event.starts_at <= pg_catalog.now() then
        if v_event.ends_at is null or v_event.ends_at > pg_catalog.now() then
          v_next := 'live';
        else
          v_next := 'frozen';
        end if;
      end if;
    elsif v_event.phase = 'live' then
      if v_event.ends_at is not null then
        if v_event.ends_at <= pg_catalog.now() then
          v_next := 'frozen';
        elsif v_event.ends_at - pg_catalog.make_interval(mins => p_rush_minutes)
          <= pg_catalog.now() then
          v_next := 'rush';
        end if;
      end if;
    elsif v_event.phase = 'rush' then
      if v_event.ends_at is not null
        and v_event.ends_at <= pg_catalog.now() then
        v_next := 'frozen';
      end if;
    end if;

    continue when v_next is null;

    update public.events
      set phase = v_next, updated_at = pg_catalog.now()
    where id = v_event.id;

    insert into public.audit_log (actor_uid, action, payload)
    values (
      null,
      'system.phase',
      jsonb_build_object(
        'event_id', v_event.id,
        'from', v_event.phase,
        'to', v_next,
        'reason', 'schedule'
      )
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    values (
      v_event.id,
      'ev:' || v_event.id::text || ':public',
      jsonb_build_object('kind', 'phase', 'phase', v_next)
    );

    insert into public.broadcast_outbox (event_id, topic, payload)
    select
      v_event.id,
      'ev:' || v_event.id::text || ':team:' || t.id::text,
      jsonb_build_object('kind', 'phase', 'phase', v_next)
    from public.teams t
    where t.event_id = v_event.id;

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke all on function public.advance_event_phases(integer) from public;

select cron.schedule(
  'taskops-advance-phases',
  '* * * * *',
  $$select public.advance_event_phases()$$
);
