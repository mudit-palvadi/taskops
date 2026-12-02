begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(6);

create temp table phase_ids (
  name text,
  id uuid
) on commit drop;

with inserted as (
  insert into public.events (name, phase, starts_at, ends_at, timezone)
  values
    ('Phase Lobby', 'lobby', now() - interval '5 minutes',
      now() + interval '2 hours', 'UTC'),
    ('Phase Live', 'live', now() - interval '1 hour',
      now() + interval '10 minutes', 'UTC'),
    ('Phase Rush', 'rush', now() - interval '1 hour',
      now() - interval '1 minute', 'UTC'),
    ('Phase Paused', 'paused', now() - interval '1 hour',
      now() - interval '1 minute', 'UTC')
  returning id, name
)
insert into phase_ids select name, id from inserted;

select is(
  public.advance_event_phases(30), 3, 'three scheduled transitions'
);

select is((
  select phase::text from public.events where name = 'Phase Lobby'
), 'live', 'lobby starts at its start time');

select is((
  select phase::text from public.events where name = 'Phase Live'
), 'rush', 'live enters rush inside the window');

select is((
  select phase::text from public.events where name = 'Phase Rush'
), 'frozen', 'rush freezes at the end time');

select is((
  select phase::text from public.events where name = 'Phase Paused'
), 'paused', 'paused is left alone');

select is((
  select count(*)::int
  from public.audit_log
  where action = 'system.phase'
    and payload ->> 'event_id' in (select id::text from phase_ids)
), 3, 'every scheduled transition is audited');

select * from finish();
rollback;
