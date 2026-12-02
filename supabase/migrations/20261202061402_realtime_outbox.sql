-- 0013 — realtime invalidation: one broadcast per outbox row
-- Producers append to broadcast_outbox; this trigger pushes a small sequence
-- to the row's topic. Clients reload the snapshot, which stays RPC-gated.
-- Team topics are public channels carrying only the outbox id.

create or replace function public.flush_broadcast_outbox()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform realtime.send(
    jsonb_build_object('seq', new.id),
    'outbox',
    new.topic,
    false
  );

  update public.broadcast_outbox
    set sent_at = pg_catalog.now()
  where id = new.id;

  return null;
end;
$$;

revoke all on function public.flush_broadcast_outbox() from public;

create trigger broadcast_outbox_send
after insert on public.broadcast_outbox
for each row execute function public.flush_broadcast_outbox();
