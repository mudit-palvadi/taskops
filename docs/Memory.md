# Task Ops 5 — Memory

**Role:** progress log. What changed and what is true now. Read this first.
**Owners:** product → `PRD.md` · rules → `Rules.md` · structure → `ARCHITECTURE.md` · plan → `Phases.md`

---

## Latest change

**2026-12-01** — Added the participant screen requirements to the PRD, rewrote the phase plan into
review-sized sub-phases, initialized git, and pushed the doc set to `origin/main`.

## Current state

- The repository contains documentation only. There is no application code, no Supabase project,
  and no CI yet.
- `docs/ARCHITECTURE.md` is the structural source of truth. It describes two Flutter apps,
  `app_player` and `app_staff`.
- `docs/PRD.md` owns product behaviour, every product number, and the participant screen
  requirements (§3.10).
- `docs/Phases.md` is split into review-sized sub-phases with owners. Dev B is blocked until
  Phase 0.14 (Gate 0).
- `split.md` at the repository root is the temporary parallel-work agreement: ownership, contract
  v2, the screen inventory, integration gates. It is deleted once G2 is stable.
- `docs/task_ops_5_draft_1_specification.md` is historical input, superseded by `PRD.md`.
- Phase 0 has not started.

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
