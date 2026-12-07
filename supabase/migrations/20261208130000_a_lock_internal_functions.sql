-- 0053 - internal RPCs must not be reachable from the public API
-- Postgres grants EXECUTE to PUBLIC by default. Most helpers only revoked
-- PUBLIC, leaving the implicit anon/authenticated grants in place. Internal
-- helpers are called by other SECURITY DEFINER functions, so the owner does
-- not need a caller grant. Admin RPCs stay authenticated but lose anon access.

do $$
declare
  r record;
begin
  for r in
    select p.oid
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = any (array[
        'resolve_meltdown',
        'build_event_archive',
        'advance_event_phases',
        'spawn_lootboxes',
        'generate_zone_grid',
        'generate_zone_grid_bbox',
        'ensure_staff_passcodes',
        'bump_rate_limit',
        'rotate_staff_passcodes',
        'tick_meltdowns',
        'tick_rotations',
        'team_session_elapsed',
        'team_session_elapsed_at',
        'staff_passcode_settings',
        'assert_admin',
        'consume_reactor_shields',
        'flush_broadcast_outbox',
        'guard_active_volunteer_station',
        'guard_meltdown_fix_spared',
        'guard_one_active_meltdown',
        'reject_rotation_checkin',
        'require_playable_event',
        'skip_rotation_reveal',
        'validate_game_config_meltdown_sites'
      ])
  loop
    execute format(
      'revoke all on function %s from public, anon, authenticated',
      r.oid::regprocedure
    );
  end loop;

  -- Admin RPCs are authenticated-only. They still call assert_admin().
  for r in
    select p.oid
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname like 'rpc_admin_%'
  loop
    execute format(
      'revoke execute on function %s from anon',
      r.oid::regprocedure
    );
  end loop;
end;
$$;
