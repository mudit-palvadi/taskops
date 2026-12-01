begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(8);

select has_table('public', 'events', 'events exists');
select has_table('public', 'riddle_sessions', 'riddle sessions exist');
select col_is_pk('public', 'lootbox_claims', 'lootbox_id', 'a lootbox is claimed once');
select has_index(
  'public', 'riddle_sessions', 'riddle_sessions_one_active',
  'one active session per team'
);
select has_index(
  'public', 'finish_claims', 'finish_claims_one_live',
  'one live claim per session'
);
select has_index(
  'public', 'sabotages', 'sabotages_one_per_imposter',
  'one sabotage per imposter'
);

select is(
  (select count(*)::int from pg_tables where schemaname = 'public' and not rowsecurity),
  0,
  'every public table has RLS enabled'
);

set local role anon;
select is(
  (select count(*)::int from public.events),
  0,
  'anon reads no rows'
);
reset role;

select * from finish();
rollback;
