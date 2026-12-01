# Task Ops 5 — Memory

**Role:** progress log. What changed and what is true now. Read this first.
**Owners:** product → `PRD.md` · rules → `Rules.md` · structure → `ARCHITECTURE.md` · plan → `Phases.md`

---

## Latest change

**2026-12-02** — Participant login is in place, the local stack migrated cleanly, and the first
pgTAP suite passes 8/8.

## Current state

- `app_player` has a login screen, auth cubit, repository, team header model, and an authenticated
  home shell. `flutter analyze` is clean and 2 widget tests pass.
- `app_staff` is **web only** (volunteer and admin entrypoints); its Android platform was removed.
- `.github/workflows/player.yml` runs format, analyze, test, and a debug APK build.
- The Supabase project `TaskOps` (`dsgusfotdnfompcnbboj`, Tokyo, free tier) has 31 public tables,
  PostGIS 3.3.7 in the `extensions` schema, and RLS enabled on every table with no policies.
- Eight migrations are applied remotely; local file names match the remote versions, latest
  `team_credentials`, `team_auth_rpcs`, `remove_device_binding`.
- `teams` has `auth_uid`, `login_name`, `login_email`; `join_code`, `team_devices`, and
  `staff_devices` are gone.
- `admin@taskops.com` has `app_metadata.role = admin` and a matching `staff` row.
- The `admin-teams` Edge Function is deployed at version 3. It creates a team auth user and team
  row, and resets a team password. `create_team` requires `event_id`.
- The full path was tested and cleaned up: create team → handle lookup → team sign-in →
  `rpc_team_me`; a non-admin JWT gets 403 and no JWT gets 401.
- Docker is running. The local database is migrated from the same eight migrations; pgTAP passes
  8/8. The local auth/rest containers are not required for the SQL tests.
- The apps are still shells; no snapshot or riddle RPC exists yet.
- `split.md` is the temporary parallel-work agreement; Dev B is blocked until Phase 0.14.

## Decisions and notes

- Player application id is `app.xynix.taskops`; the Kotlin package path moved to
  `app/xynix/taskops`. The volunteer surface is a web app, not Android.
- **Team identity:** the admin registers each team with its name and password. The app resolves the
  name through `rpc_team_login_name` to a synthetic email, signs in with `signInWithPassword`, then
  reads the header with `rpc_team_me`. Anonymous auth and join codes are no longer used. One device
  per team is enforced at distribution, not by the app.
- Account creation and password reset run through the `admin-teams` Edge Function, which verifies
  the admin JWT before using `service_role`.
- The Supabase MCP exposes projects, SQL, migrations, Edge Functions, logs, and keys, but **no auth
  configuration**. Enabling anonymous sign-ins and disabling email confirmation is a dashboard step.
- The Oracle schema review found no blocking DDL errors. Applied fixes: single-use imposter index,
  meltdown site/meltdown composite FK, radar expiry handling note, claim void/redeem exclusion,
  one check-in per session, interval close-pair check, event time order, `max_awards` dropped,
  `game_config_history` added.
- `rpc_event_snapshot.seq` is `broadcast_outbox.id`; positions always resync in full.
- Every new table enables RLS in its own migration.

## Blocked or waiting

- `supabase start` is retrying; the local stack URL and keys are not recorded yet.
- The admin account Edge Function needs its first deploy and an admin JWT test.

## Next step

Phase 0.5b and 0.6: pgTAP against the local stack, then team credential lookup, device bind, the
admin create-team Edge Function, staff accounts, and the first seed event.

## Decisions locked (do not reopen without a product change)

- Split: Dev A owns `supabase/` core objects and RPCs plus the player shell, riddle, session,
  scoring, sabotage, leaderboard, shop; Dev B owns map, lootbox, radar, gates, AR, and `app_staff`.
- Both developers may write migrations, under the rules in `split.md` §2.2.
- Mini-games gate randomly locked riddles and lootboxes; Dev B owns the puzzles, Dev A owns the
  riddle session that requires the gate record.
- Contract: schema plus the JSON shapes in `split.md` §4; additive changes only while parallel work
  runs.
- Client: Flutter, two apps, `flutter_bloc` state.
- Backend: Supabase Free — Postgres with PostGIS, Auth, Realtime Broadcast, Edge Functions,
  `pg_cron`.
- Map: Mapbox (`mapbox_maps_flutter`), public token injected at build time.
- Scoring is server-computed; clients never write game state; points and energy are ledgers.
- Riddle clock is the sum of server-stamped intervals; device off cannot stop it.
- The event passcode is staff-held and pauses a riddle; teams cannot pause themselves.
- One riddle may be active per team; any number may be paused.
- A dismissed finish QR voids its claim; the volunteer cannot score without a QR.
- Anti-spoofing and anti-camping mechanics are not modelled.
- Cost must remain $0.

## Open items

All undecided product values live in `PRD.md` §8. Do not seed any of them into code.

## Next step

Stage 0 of `split.md`: freeze the contract, Dev A creates the schema and RPC stubs with fixtures,
Dev B scaffolds the map, lootbox, radar, gate, and staff surfaces against them. Then Phase 0.
