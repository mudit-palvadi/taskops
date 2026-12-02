-- 0012 — authoritative server time for the client clock offset

create or replace function public.rpc_server_time()
returns timestamptz
language sql
security definer
set search_path = ''
stable
as $$
  select pg_catalog.now();
$$;

revoke all on function public.rpc_server_time() from public;
grant execute on function public.rpc_server_time() to anon, authenticated;
