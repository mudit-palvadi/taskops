begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(8);

select ok(
  not has_function_privilege(
    'anon',
    'public.resolve_meltdown(uuid,text,uuid)',
    'EXECUTE'
  ),
  'anon cannot resolve a meltdown'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.resolve_meltdown(uuid,text,uuid)',
    'EXECUTE'
  ),
  'teams cannot resolve a meltdown directly'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.build_event_archive(uuid)',
    'EXECUTE'
  ),
  'anon cannot dump an event archive'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.build_event_archive(uuid)',
    'EXECUTE'
  ),
  'teams cannot dump an event archive'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.advance_event_phases(integer)',
    'EXECUTE'
  ),
  'anon cannot advance event phases'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.advance_event_phases(integer)',
    'EXECUTE'
  ),
  'teams cannot advance event phases'
);

select ok(
  not has_function_privilege('anon', 'public.rpc_admin_events()', 'EXECUTE'),
  'anon cannot call admin RPCs'
);

select ok(
  has_function_privilege(
    'authenticated',
    'public.rpc_admin_events()',
    'EXECUTE'
  ),
  'authenticated admins can still call admin RPCs'
);

select * from finish();
rollback;
