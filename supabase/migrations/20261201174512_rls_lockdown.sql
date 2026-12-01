-- 0004 — default-deny RLS baseline
-- No policies are created on purpose: every client read and write goes through a
-- security-definer RPC. Adding a policy is a deliberate, reviewed change.

do $$
declare
  r record;
begin
  for r in
    select schemaname, tablename
    from pg_tables
    where schemaname = 'public'
  loop
    execute format(
      'alter table %I.%I enable row level security',
      r.schemaname,
      r.tablename
    );
  end loop;
end;
$$;
