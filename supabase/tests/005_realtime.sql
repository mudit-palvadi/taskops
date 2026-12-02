begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(3);

select has_function(
  'public', 'flush_broadcast_outbox', array[]::text[],
  'outbox flush function exists'
);

select has_trigger(
  'public', 'broadcast_outbox', 'broadcast_outbox_send',
  'outbox send trigger exists'
);

insert into public.events (name, phase, timezone)
values ('Realtime Test', 'live', 'UTC');

insert into public.broadcast_outbox (event_id, topic, payload)
select id, 'ev:' || id::text || ':team:test', '{"kind": "test"}'::jsonb
from public.events
where name = 'Realtime Test';

select ok(
  (
    select sent_at is not null
    from public.broadcast_outbox
    where payload = '{"kind": "test"}'::jsonb
    limit 1
  ),
  'an inserted outbox row is flushed'
);

select * from finish();
rollback;
