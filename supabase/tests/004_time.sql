begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(2);

select has_function(
  'public', 'rpc_server_time', array[]::text[], 'server time exists'
);

select ok(
  abs(extract(epoch from (public.rpc_server_time() - now()))) < 5,
  'server time is current'
);

select * from finish();
rollback;
