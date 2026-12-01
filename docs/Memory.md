# Task Ops 5 — Memory

**Role:** progress log. What changed and what is true now. Read this first.
**Owners:** product → `PRD.md` · rules → `Rules.md` · structure → `ARCHITECTURE.md` · plan → `Phases.md`

---

## Latest change

**2026-12-01** — Phase 0 started: both Flutter shells scaffolded, player CI added, and the baseline
schema applied to the TaskOps Supabase project.

## Current state

- `app_player` and `app_staff` exist and pass `flutter analyze` and their widget tests.
- `app_staff` has `main_volunteer.dart` and `main_admin.dart`; both use the same shell with a role.
- `.github/workflows/player.yml` runs format, analyze, test, and a debug APK build.
- The Supabase project `TaskOps` (`dsgusfotdnfompcnbboj`, Tokyo, free tier) has 33 public tables,
  PostGIS 3.3.7 in the `extensions` schema, and RLS enabled on all 33 tables with no policies.
- Five migrations are applied remotely; local file names match the remote versions:
  `20261201174343_core_world`, `20261201174359_sessions_scoring`, `20261201174453_play_ops`,
  `20261201174512_rls_lockdown`, `20261201174535_constraint_fixes`.
- Docker is not running, so there is no local Supabase stack and no pgTAP run yet.
- No RPC exists yet. The apps are shells.
- `split.md` is the temporary parallel-work agreement; Dev B is blocked until Phase 0.14.

## Decisions and notes

- App org is `com.taskops` (`com.taskops.player`, `com.taskops.staff`). Change before release if a
  different domain is preferred.
- The Oracle schema review found no blocking DDL errors. Applied fixes: single-use imposter index,
  meltdown site/meltdown composite FK, radar expiry handling note, claim void/redeem exclusion,
  one check-in per session, interval close-pair check, event time order, `max_awards` dropped,
  `game_config_history` added.
- `rpc_event_snapshot.seq` is `broadcast_outbox.id`; positions always resync in full.
- Every new table enables RLS in its own migration.

## Blocked or waiting

- Anonymous sign-ins and disabled email confirmation must be enabled in the Supabase dashboard
  before Phase 0.6 can be tested. The MCP has no auth-config tool.
- Docker Desktop must be started for the local stack and pgTAP.

## Next step

Phase 0.5b and 0.6: pgTAP once Docker runs, then seed, anonymous auth, staff auth, and join code.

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
