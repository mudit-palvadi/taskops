-- 0014 — phase gates at the data layer
-- Play writes are only allowed while the event is live or in rush. Pausing,
-- voiding, lookup, and snapshots stay available after the freeze.

create or replace function public.require_playable_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
  v_phase public.event_phase;
begin
  if tg_table_name = 'finish_claims' then
    select t.event_id into v_event_id
    from public.teams t
    where t.id = new.team_id;
  else
    v_event_id := new.event_id;
  end if;

  select e.phase into v_phase
  from public.events e
  where e.id = v_event_id;

  if v_phase is null then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if v_phase not in ('live', 'rush') then
    raise exception 'event_not_live' using errcode = 'P0001';
  end if;

  return new;
end;
$$;

revoke all on function public.require_playable_event() from public;

create trigger riddle_sessions_playable
before insert on public.riddle_sessions
for each row execute function public.require_playable_event();

create trigger riddle_sessions_resume_playable
before update of state on public.riddle_sessions
for each row
when (old.state = 'paused' and new.state = 'active')
execute function public.require_playable_event();

create trigger finish_claims_playable
before insert on public.finish_claims
for each row execute function public.require_playable_event();

create trigger checkins_playable
before insert on public.checkins
for each row execute function public.require_playable_event();
