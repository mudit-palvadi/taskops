# Task Ops 5 — Memory

**Role:** progress log. What changed and what is true now. Read this first.
**Owners:** product → `PRD.md` · rules → `Rules.md` · structure → `ARCHITECTURE.md` · plan → `Phases.md`

---

## Latest change

**2026-12-02** — Staff model approved by A + B: admin full-control dashboard; volunteer
station-scoped claim scoring plus a personal rotating passcode (station-scoped; an admin code works
anywhere; pauses are audited). Codes rotate every 5 minutes; grace/format remain open. One station
per volunteer, many volunteers per station; the admin creates, assigns, and deactivates volunteers;
typed claim-code fallback retained. Implementation is blocked on 1A.12.
**2026-12-03** — Staff auth closes the profile and station-scope gaps: `rpc_staff_me` returns the
active staff row and station, sign-in/restore reject inactive, team, or unassigned accounts, and the
app signs out on an external Supabase sign-out. The `staff_volunteer_station_required` invariant
keeps a volunteer's station non-null. 38 staff tests pass; the DB suite passes 74 assertions in 8
files.
**2026-12-02** — Staff web auth: email/password sign-in, role from the active staff row loaded
through `rpc_staff_me`, session restore, sign-out, and a GoRouter auth gate with separate
`/volunteer` and `/admin` surfaces and role guards. Non-staff sessions are cleared and auth errors
distinguish bad
credentials from network failure. 28 staff tests pass; `staff.yml` runs format, analyze, tests, and
both web builds on Flutter 3.47.8.
**2026-12-02** — Settings screen with the privacy policy and sign-out; the session clears and
returns to the login route. The home settings entry is in place. 78 Flutter tests pass.
**2026-12-02** — Demo event seeded: `generate_zone_grid` (12 hex zones), 3 placeholder tasks and
stations, Demo Team and a demo volunteer with verified remote logins, and the demo run book in
`docs/DEMO_EVENT.md`. Run length is 3–4 hours; the real grid/campus content is still open.
60 database assertions pass; Flutter is unchanged at 75 tests.
**2026-12-02** — P-03 location gate: after login the app checks permission, shows a rationale with
“Allow location” or “Open settings” when permanently denied, rechecks on resume, and starts the
tracker only when granted. Permission errors re-open the screen. 75 Flutter tests pass.
**2026-12-02** — The riddle screen now reacts to live phase changes: a paused event shows a pause
notice; frozen/published show a closed notice and disable Complete. 71 Flutter tests pass.
**2026-12-02** — Admin award void: `rpc_admin_void_award` reverses a check-in's total with a
negative ledger row, requires a reason, is idempotent, audits the actor, and broadcasts the team
delta. 57 database assertions pass; Flutter is unchanged at 70 tests.
**2026-12-02** — P-06 zone sheet: a reusable `ZoneSheet` lists a zone's riddles with their state,
gate badge, and “clear the gate first” rule; the home opens it from a zone header. 70 Flutter tests
pass.
**2026-12-02** — Live arrival: the tracker publishes server-confirmed arrival ids on an app-scoped
bus, and an open riddle screen shows “you're here” with the task coordinates without reopening.
66 Flutter tests pass.
**2026-12-02** — The home is phase-aware: lobby, paused, results-freeze, and published states.
Published/frozen show the standings and the team's own result, the map is hidden, and paused play
cannot start or resume riddles. 64 Flutter tests pass.
**2026-12-02** — Android release setup: upload-key signing, the `INTERNET` permission, the new
adaptive app icon, a player-only `codemagic.yaml` for tag-driven Play internal uploads, and
`docs/RELEASE.md`. The app version is **0.0.1-alpha** (version code 1). The first AAB is built
locally; later releases are tagged (`v0.0.2-alpha` …) and uploaded by Codemagic.
**2026-12-02** — Admin core RPCs are live: `rpc_admin_set_phase` (audited, broadcasts to the
public and team topics), `rpc_admin_correct_points` (ledger + cache + audit), and
`rpc_admin_grant_imposter`. `inject_sabotage` and `void_award` remain in 1A.10. 53 database
assertions pass; Flutter is unchanged at 60 tests.
**2026-12-02** — Riddle P-07/P-08 states are in: the zone label, the server-confirmed arrival
banner with coordinates, and a map shortcut. The app root now provides `RiddleRepository` (it was
missing) and scopes the router per app instance. 60 Flutter tests pass.
**2026-12-02** — Play writes are phase-gated at the data layer: new or resumed riddle sessions,
finish claims, and check-ins require `live` or `rush`; pausing, voiding, lookup, and snapshots
still work after the freeze. PRD P-02 now matches the team name/password login. 57 Flutter tests
and 45 database assertions pass.
**2026-12-02** — Leaderboard screen added: ranks, the team row highlighted, the top three masked
in rush, a self row outside the top, and a 30 s pull refresh from the home action. 54 Flutter tests
pass.
**2026-12-02** — Realtime invalidation is wired: an outbox trigger broadcasts a sequence to the
event/team topic, and the app subscribes after login, refreshes silently on events, and
pauses/resumes with the app lifecycle. 45 Flutter tests and 40 database assertions pass.
**2026-12-02** — Riddle screen added: the locked running clock, passcode pause sheet, Complete
task with the QR claim, cancel-on-back, and route wiring from the home list. 41 Flutter tests pass.
**2026-12-02** — Riddle session layer added: session/claim models, display clock, Supabase
repository, and a cubit for open/complete/cancel/unlock. 34 Flutter tests pass; the screen UI is
next.
**2026-12-02** — Server clock and the `/map` route stub are in: RPC `rpc_server_time`, offset
model, home map button, and the route. 23 Flutter tests and 37 database assertions pass.
**2026-12-02** — Location tracking is wired: `GeolocatorPositionSource`, Android foreground
permissions, the tracker starts after login, and a reveal/arrival report reloads the snapshot.
20 Flutter tests pass.
**2026-12-02** — Location pipeline added: position batcher, tracker, and Supabase reporter with
8 new tests. Not wired into the app yet; the geolocator source is next.
**2026-12-02** — The participant app now loads the snapshot: home shows the team, the active
riddle, paused riddles, and zone-grouped riddle text. Branch `a/snapshot-home`; 8 Flutter tests
pass.
**2026-12-02** — Session and claim RPCs are live: open, passcode pause/resume, complete, cancel,
volunteer lookup, and redeem. The local stack runs 11 migrations and 35 pgTAP assertions pass.
**2026-12-02** — Published the privacy policy at
`https://sites.google.com/view/taskops-privacy-policy` for Android Club, contact
dev.muditp@gmail.com. The markdown source is kept local and is not pushed to GitHub.

## Current state

- `app_player` has a login screen, auth cubit, snapshot model, `HomeCubit`, a riddle-list home,
  a server clock, a `/map` route stub, the riddle screen, a leaderboard screen, the zone sheet, and
  settings with sign-out. `flutter analyze` is clean and 78 tests pass.
- The home reacts to `event.phase`: lobby shows a start-soon state; paused blocks new/resumed
  riddles; frozen shows provisional standings; published shows final standings and the team result.
  The map FAB is hidden outside live/rush/paused.
- The riddle screen shows its zone, a map shortcut, and — only when the snapshot says the task is
  `arrived` — the arrival banner with the task coordinates and “find the volunteer”. A
  server-confirmed arrival received while the screen is open updates it immediately; the app root
  also provides the `ArrivalEvents` bus. Realtime phase broadcasts pause or close the riddle and
  disable Complete.
- The app root provides `RiddleRepository`; `TaskOpsPlayerApp` owns a router per instance so a new
  app (or test) starts at `/`.
- Location is gated after login: `LocationPermissions` checks/requests access, a permission
  rationale screen offers “Allow location” or “Open settings”, and the tracker starts only when
  granted. A denial or a revoked permission reopens the screen; resume rechecks. The player uses
  location only (no camera or notifications yet).
- Play writes are phase-gated in Postgres: `riddle_sessions` inserts/resumes, `finish_claims`
  inserts, and `checkins` inserts raise `event_not_live` outside `live`/`rush`. Unlock, cancel,
  lookup, and snapshots stay available after the freeze.
- The leaderboard is pull, not push: it refetches the snapshot when opened and every 30 s while
  visible. Decay is already applied by `rpc_redeem_claim` on the summed active time.
- Realtime invalidation: `SnapshotEvents` subscribes to `ev:{eventId}:team:{teamId}` after the
  first snapshot, reloads silently on `outbox` broadcasts, pauses on background, and catches up on
  resume. The broadcast payload is only `{seq}`; all game data stays behind the snapshot RPC.
  Team topics are public channels, so a guessed topic leaks nothing.
- The riddle screen opens from any non-completed, gate-cleared task. It runs a display clock from
  the server elapsed, pauses through the passcode sheet, shows the claim QR, and cancels the claim
  when the QR page is left. Redemption closes the riddle via `rpc_cancel_claim` returning
  `redeemed`.
- The location tracker starts after login from `GeolocatorPositionSource` (high accuracy, 10 m
  distance filter — provisional until the PRD position interval is confirmed). Android foreground
  location permissions are declared. A reveal or arrival reloads the snapshot.
- `app_staff` is **web only** (volunteer and admin entrypoints); its Android platform was removed.
  It signs staff in with email/password, loads the role and station from the active staff row via
  `rpc_staff_me` (seeded in `app_metadata.role`), rejects inactive, team, or unassigned accounts,
  restores a session, signs out, and routes by role to `/volunteer` or `/admin` with role guards.
  It also signs out on
  an external Supabase sign-out. The volunteer shell shows its station and passcode/scan
  placeholders; the admin shell lists the full-control sections. The passcode and claim/score
  actions still wait on 1A.12 and the volunteer claim flow.
- `.github/workflows/player.yml` pins Flutter **3.47.8** and runs format, analyze, test, and a debug
  APK build. `codemagic.yaml` adds a tag-triggered release workflow that uploads a signed AAB to the
  Play internal track; setup is in `docs/RELEASE.md`.
- `.github/workflows/staff.yml` checks the staff app on the same pinned Flutter version: format,
  analyze, test, and both web entrypoints.
- `.github/workflows/db.yml` starts the local Supabase stack and runs `supabase test db` for every
  migration or database-test change.
- The app version is **0.0.1-alpha+1**; Android target SDK is 36. The adaptive launcher icon and
  the 512 × 512 Play icon are generated from `app_player/assets/icon/app_icon.png`.
- The Supabase project has 31 public tables, PostGIS 3.3.7 in `extensions`, and RLS on every table.
- Sixteen migrations are applied remotely, latest `20261202100802_admin_void`.
  The seventeenth is `20261202140405_zone_grid`.
- The eighteenth migration is `20261202160000_b_staff_profile` (`rpc_staff_me`). The nineteenth is
  `20261203090000_a_staff_station_required` (B-authored for A review). Both must be applied to the
  remote before the staff app can load a profile and sign in.
- `generate_zone_grid(event, lat, lng, cell_m, radius_cells)` builds hex zones around a center;
  the demo seed uses 12.9716/77.5946, 120 m cells, 3 cells.
- The remote has a **test-only demo event**: 12 zones, 3 pre-revealed placeholder tasks, Demo
  Team (`TaskOpsDemo2026!`), and a demo volunteer (`TaskOpsVol2026!`). The run book is
  `docs/DEMO_EVENT.md`. The real campus/grid and 12–15 riddles are still open.
- `rpc_server_time`, `rpc_event_snapshot`, `rpc_zone_riddles`, `rpc_report_positions`,
  `rpc_open_riddle`, `rpc_unlock_riddle`, `rpc_complete_task`, `rpc_cancel_claim`,
  `rpc_claim_lookup`, and `rpc_redeem_claim` are live.
- `rpc_admin_set_phase`, `rpc_admin_correct_points`, `rpc_admin_grant_imposter`, and
  `rpc_admin_void_award` are live. All require an active admin staff row, write `audit_log`, and
  append to `broadcast_outbox`; phase changes publish to the public and every team topic.
  `inject_sabotage` remains in 1A.10.
- Sessions and claims are covered by `003_sessions.sql` (24 assertions); `004_time.sql` covers the
  clock, `005_realtime.sql` covers the outbox trigger, `006_admin.sql` covers the admin RPCs
  (12 assertions), and `007_grid.sql` covers the hex grid (3 assertions). The snapshot still hides
  task coordinates until arrival.
- `admin@taskops.com` has `app_metadata.role = admin` and a `staff` row.
- The `admin-teams` Edge Function is at version 3 (create team, reset password).
- Docker is running. The local stack is migrated through all 19 migrations and `supabase test db`
  passes 74 assertions across `001`–`008`.
- TDD applies to the app; database tests are regression tests written with the migration.
- `split.md` is the temporary parallel-work agreement. Gate 0 handover (0.14) is still open for the
  B-owned designs; Dev B's independent staff auth is in place.

## Decisions and notes

- Player application id is `app.xynix.taskops`; the Kotlin package path moved to
  `app/xynix/taskops`. The volunteer surface is a web app, not Android.
- Riddle count is **12–15** (may change); staffing is 3× that. Run length is **3–4 hours**;
  heat structure is still open. The demo seed uses 3 placeholder riddles and 4 hours.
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

- The staff app needs `20261202160000_b_staff_profile` and
  `20261203090000_a_staff_station_required` applied to the remote before sign-in can load a
  profile.
- Dev A: 1A.12 per-volunteer passcode and rate limiting, `rpc_admin_inject_sabotage`, and the
  meltdown RPCs.
- Gate 0 handover is still open for the seven B-owned participant designs.
- `admin-staff` (volunteer provisioning) is approved for Dev B but not implemented.

## Next step

Dev A: 1A.12 (passcode, station scope, audit, rate limiting). Dev B: volunteer claim flow against
`rpc_claim_lookup` / `rpc_redeem_claim`, then the admin dashboard slices.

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
- The staff passcode is personal to each volunteer, station-scoped, and audited; an admin code works
  at any station. Codes rotate every five minutes; grace and format are open.
  A visible personal code is traceable but still shareable, so teams can pause themselves if they
  see it; rotation and rate limiting are mitigations, not a hard guarantee.
- One station per volunteer; a station can have several volunteers. The admin creates, assigns, and
  deactivates volunteers through `admin-staff`; the typed claim-code fallback is retained.
- One riddle may be active per team; any number may be paused.
- A dismissed finish QR voids its claim; the volunteer cannot score without a QR.
- Anti-spoofing and anti-camping mechanics are not modelled.
- Cost must remain $0.

## Open items

All undecided product values live in `PRD.md` §8. Do not seed any of them into code.

## Next step

See “Next step” above. Stage 0 is complete except the Gate 0 design handover; Phase 1 is in
progress.
