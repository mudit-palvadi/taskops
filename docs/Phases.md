# Task Ops 5 — Phases

**Role:** plan. Checkboxes, owners, and dependencies only.
**Status:** Phase 0 core complete except Gate 0 sign-off (0.14). Phase 1: Dev A's 1A core and
hardening are complete. Dev B's staff auth/profile/routes, VIT map viewport, and the volunteer claim
flow are merged; the player-to-volunteer score loop is verified end to end. The demo map now uses a
VIT hex grid with a night basemap; unexplored zones are cloudy until the team visits them, and normal
zone taps no longer reveal riddles. The shop radar opens the map overlay with a 30 s expiry.
2A.1 (shop use), 2A.2 (radar, one per team, 30 s), 2A.3, 2A.4, 2B.1, 2B.2, 2B.4, 2B.5, and
2B.6 are live, as are the admin teams/staff/station/live-map/audit/corrections screens. Rotating
blackouts, the 80 m demo grid, map-only sabotage zone picking, and the firewall/meltdown site fix
are in. Remaining B work: the two-client blackout check, P-19 camera scan, P-23 AR, and the staff
web HTTPS deploy. P-12 gates are implemented and live on every lootbox; riddles use the 70% gate rule.
**Numbers:** `docs/PRD.md` · **Progress:** `docs/Memory.md` · **Split:** `split.md`

Each sub-phase is one pull request. If a sub-phase mixes two concerns or the diff stops being
reviewable in one sitting, split it before starting.

**Critical path:** Gate 0 (0.14) is still unsigned. B started 1B.0–1B.2 by agreement because A's
schema, RPCs, shell, and position service are live; the remaining B surfaces still depend on them.

---

## Documentation baseline

- [x] Product spec (`docs/PRD.md`)
- [x] Working rules (`docs/Rules.md`)
- [x] Architecture (`docs/ARCHITECTURE.md`)
- [x] Phase plan (`docs/Phases.md`)
- [x] Progress log (`docs/Memory.md`)
- [x] Risk list (`docs/POTENTIAL_ISSUES.md`)
- [x] Parallel split (`split.md`)

## Phase 0 — Core unblock (Dev A only)

| # | Deliverable | Owner | Depends on |
| --- | --- | --- | --- |
| [x] 0.1 | `app_player` scaffold: folders, router, theme, analyzer, first test | A | — |
| [x] 0.2 | `app_staff` web skeleton that builds; B takes ownership after Gate 0 | A | 0.1 |
| [x] 0.3 | Player CI: analyze, test, build | A | 0.1 |
| [x] 0.4 | Baseline schema applied to the TaskOps project (MCP) | A | — |
| [x] 0.5a | RLS enabled on every table, default deny | A | 0.4 |
| [x] 0.5b | First pgTAP suite; local stack migrations and tests | A | 0.5a |
| [x] 0.6a | Team credentials: name lookup, `rpc_team_me`, `admin-teams` Edge Function | A | 0.4 |
| [x] 0.6b | Seed event and staff accounts | A | 0.6a |
| [x] 0.7 | Contract-first player RPCs: zone riddles, snapshot, positions (fixture stubs skipped) | A | 0.4 |
| [x] 0.8a | `rpc_event_snapshot` and `rpc_zone_riddles` with coordinate gating | A | 0.7 |
| [x] 0.8b | Realtime invalidation pipeline | A | 0.8a |
| [x] 0.9 | PostGIS grid generation, zones, tasks, stations seed | A | 0.5 |
| [x] 0.10 | Position report, zone resolve, arrival detection | A | 0.5a |
| [x] 0.11 | Player shell: clock sync, session bootstrap, error states | A | 0.1, 0.6 |
| [x] 0.12 | Core `LocationService` and outbound queue | A | 0.10, 0.11 |
| [x] 0.13 | `/map` route stub and `/map?mode=zone_pick` interface | A | 0.11 |
| 0.14 | **Gate 0:** fixtures match the contract, interfaces exist, B screen designs agreed | A + B | all above |

**Exit:** the player app runs end-to-end on fixtures; Dev B is unblocked.

*0.6b/0.9 currently cover the demo placeholders. The real campus, grid, station locations, and
12–15 riddles are still pending; see `docs/DEMO_EVENT.md`.*

## Phase 1 — Playable core

### Dev A

| # | Deliverable | Depends on |
| --- | --- | --- |
| [x] 1A.1 | Home and riddle list, zone sheet | 0.13 |
| [x] 1A.2 | Riddle open, session, timestamp clock | 1A.1 |
| [x] 1A.3 | Passcode pause, paused list, resume | 1A.2 |
| [x] 1A.4 | Complete task, claim, QR, cancel on back | 1A.2 |
| [x] 1A.5 | Claim lookup, redeem, ledger entries | 1A.4 |
| [x] 1A.6 | Decay and leaderboard | 1A.5 |
| [x] 1A.7 | Energy ledger, shop shell, hint purchase | 1A.5 |
| [x] 1A.8 | Imposter grant and zone block (server + UI) | 1A.6 |
| [x] 1A.9 | Meltdown server: state, sites, penalty, resolve | 1A.8 |
| [x] 1A.10 | Admin core RPCs: phase, grant, inject, correct, void | 1A.8 |
| [x] 1A.11 | Event ended and final standings | 1A.6 |
| [x] 1A.12 | Per-volunteer 5-minute rotating passcode: derivation/grace, station scope, pause audit, `rpc_staff_passcode`, `rpc_admin_rotate_passcode`, `rpc_unlock_riddle` update | 1A.3 |
| [x] 1A.13 | Staff volunteer station invariant (B-authored, A review) | 1A.5 |

**Notes:** 1A.5's server side (lookup, redeem, ledger) is complete; the volunteer UI is 1B.4.
1A.10 is live: phase, grant, correct, void, and sabotage inject/cancel. The admin read RPCs
(events, teams, check-ins, standings, audit) are live, so 1B.5/1B.7 can build their lists. 1A.12
is live; the staff passcode display and force-rotate UI are 1B.4/1B.5. The lost-team exit
(`rpc_exit_riddle`) lets any active volunteer stop the clock without the station check; the normal
station pause remains on `rpc_unlock_riddle`. 1A.7's server and
shop/hint UI are live; item costs, task energy, and shield duration are demo placeholders. 1A.8's
server and P-16 UI are live; 1A.9's server and P-16 reactor are live. The imposter marker clears
when the zone block expires or the meltdown resolves/fails; an admin cancel or force-resolve/fail
also clears it. The 1A hardening pass (PI-28 to PI-34) is in `0027_a_hardening`. B owns the P-18
map and P-19 site QR.

### Dev B (Gate 0 open by agreement)

| # | Deliverable | Depends on |
| --- | --- | --- |
| [x] 1B.0 | Staff web auth: email/password, `rpc_staff_me` profile, role routes | 0.2 |
| [x] 1B.1 | Map basemap, zones, own position, accuracy ring | 0.14 |
| 1B.2 | Map markers: flags, lootboxes, blackouts | 1B.1 |
| 1B.3 | Meltdown map mode and site QR scan | 1B.2, 1A.9 |
| [x] 1B.4 | Volunteer web: sign-in, own rotating passcode, scan or typed claim code, lookup, points | 1A.5, 1A.12 |
| [x] 1B.5 | Admin console shell, phase control, live map, own passcode view/force-rotate | 1A.10, 1A.12 |
| [x] 1B.6 | Admin staff and station management, volunteer create/assign/deactivate | 1B.5 |
| [x] 1B.7 | Admin team registration and password reset UI | 1B.5, 0.6 |

**Exit:** one team, one volunteer, one admin complete the full riddle-to-score loop on a fixture
event, then on the local database.

**Notes:** PR #42 merged the VIT map viewport and basic score loop; the demo now uses the 70-zone
hex grid from `generate_zone_grid_bbox` with the Mapbox night preset. Zone fog is implemented:
`zone_visits`/`explored`, a cloudy overlay and no label for unexplored zones, and no riddle sheet on
normal map taps; the zone picker still selects. Completed tasks keep their zone normal and show a
flag at the exact point; the own-position marker is high-contrast. 1B.1 is verified; 1B.2's
lootbox markers and live map are implemented, but the two-client blackout check remains. 1B.4 is
verified with typed claim entry; the phone-browser camera scan waits on the staff web HTTPS deploy.
1B.5's admin console now includes the live map, teams, staff/stations, sabotage, audit/CSV export,
and phase/passcode/claim controls; the corrections tile is still locked. 1B.6 uses the
`admin-staff` Edge Function and the new station/staff RPCs; 1B.7 uses the existing `admin-teams`
function. 1B.3's server QR read `rpc_admin_meltdown` is live; B's P-18/P-19 UI remains. The player
radar and lootbox overlays are implemented.

## Phase 2 — Lootboxes, economy, radar

### Dev A

| # | Deliverable | Depends on |
| --- | --- | --- |
| [x] 2A.1 | Shield purchase, effect, and shop use | 1A.7 |
| [x] 2A.2 | Radar purchase and 30 s active scan | 1A.7 |
| [x] 2A.3 | Rush phase, multipliers, leaderboard masking | 1A.6 |
| [x] 2A.4 | Point corrections and void flow | 1A.10 |

**Notes:** 2A.3/2A.4 are live in 1A.6/1A.10. 2A.1's purchase, one-per-team limit, effect, and shop
use are live. 2A.2 is one purchase per team and 30 s active; the shop opens the map with the captured
team positions, and the use writes `radar_scans`. B's 2B.4 map overlay is implemented.

### Dev B

| # | Deliverable | Depends on |
| --- | --- | --- |
| [x] 2B.1 | Lootbox tables, spawn, claim RPC, already-looted | 0.14 |
| [x] 2B.2 | Lootbox UI: proximity, open, reward reveal | 2B.1, 1B.1 |
| [x] 2B.3 | Radar RPC and table | 0.14 |
| [x] 2B.4 | Radar overlay with expiry | 2B.3, 1B.1 |
| [x] 2B.5 | Admin sabotage injection and cancellation UI | 1B.5, 1A.8 |
| [x] 2B.6 | Admin audit view and standings export | 1B.5 |

**Notes:** Lootboxes are server-authoritative (`spawn_lootboxes`, `rpc_open_lootbox`, first-claim-wins
PK, per-team idempotency) with the P-11 sheet and map taps. The remote demo has 3 placeholder boxes;
claim radius and drop weights are demo-only and remain open in `PRD.md` §8. The admin console has
sabotage inject/cancel and audit/CSV export; the corrections tile is still locked.

**Exit:** a lootbox race yields one winner; radar reveals all teams and expires; energy is spent
exactly once per purchase.

## Phase 3 — Gates

### Dev A

| # | Deliverable | Depends on |
| --- | --- | --- |
| [x] 3A.1 | `rpc_gate_passed` and gate guard in `rpc_open_riddle` | 1A.2 |

### Dev B

| # | Deliverable | Depends on |
| --- | --- | --- |
| [x] 3B.1 | Gate engine: seed, route, result contract | 0.14 |
| [x] 3B.2 | Code-debugging mini-game | 3B.1 |
| [x] 3B.3 | Wire-routing mini-game | 3B.1 |
| [x] 3B.4 | Terminal-commands mini-game | 3B.1 |
| [x] 3B.5 | Gate integration in the riddle flow | 3B.2, 3A.1 |
| [x] 3B.6 | Gate integration in the lootbox flow | 3B.2, 2B.2 |

**Exit:** a gated riddle cannot be opened until its gate passes; a gated lootbox cannot be claimed
until its gate passes; seeds match across a team's device. Every lootbox is gated; riddles use a 70%
gate chance at creation. The demo fixture gates riddle 2 (the revealed riddle) and leaves riddle 1
ungated so both flows are visible.

## Phase 4 — AR

| # | Deliverable | Owner | Depends on |
| --- | --- | --- | --- |
| 4.1 | Camera preview, heading fusion, projected marker | B | 2B.2 |
| 4.2 | Scan confirmation with a fresh fix inside the radius | B | 4.1 |
| 4.3 | Optional ARCore tier behind a flag | B | 4.2 |

**Exit:** AR succeeds only inside the claim radius and is otherwise a visual fallback.

## Phase 5 — Hardening

| # | Deliverable | Owner | Depends on |
| --- | --- | --- | --- |
| 5.1 | G1: position to zone to riddle list | A + B | Phase 1 |
| 5.2 | G2: riddle, gate, QR, score, leaderboard | A + B | Phase 3 |
| 5.3 | G3: both sabotages end to end | A + B | Phase 2 |
| 5.4 | G4: lootbox race, radar expiry | A + B | Phase 2 |
| 5.5 | G5: full dry run on the real campus | A + B | 5.1–5.4 |
| [x] 5.6 | Backup and restore drill | A | 5.5 |
| 5.7 | Load run with simulated devices | B | 5.5 |
| [x] 5.8 | Post-event archive and truncation | A | 5.5 |
| [x] 5.9 | Slot reset, per-slot archive, and admin reset/archive UI | A + B | 5.8 |
| [x] 5.10 | Per-team reset, volunteer passwords, named exit audit, random lootbox placement | A + B | 5.9 |

**Notes:** 5.6's scripts, encrypted backup workflow, and local + CI restore drills are in place
(`docs/BACKUP.md`); repeat the drill on the real campus during 5.5. 5.8's archive RPC and tests
are in place; run it after the real event.

**Exit:** reconnect never duplicates an award; restore succeeds; the archive is written.

## Cut order

If time runs short: AR, then lootbox tier variety, then gates, then rotation. Never cut scoring or
the riddle session.

## Admin console slice (2026-12-05)

Delivered on `b/admin-console` (base `0505f3f`) for review:

- [x] 1B.7 Teams: `AdminTeamsScreen` and `AdminTeamsRepository` around `rpc_admin_teams` and the existing `admin-teams` Edge Function; create/reset dialogs, one-time password display, error mapping, fake-client tests.
- [x] 1B.6 Staff/stations: `AdminStaffScreen` Stations and Volunteers tabs; `0034_b_admin_console` station/staff/zones/sabotage reads plus station create/update, volunteer assignment, activation, and last-admin guard; `admin-staff` Edge Function with active-admin-row auth, volunteer create/reset, station validation, auth-user compensation, and password-free audit.
- [x] 1B.5 Live map: `AdminMapScreen` with `CustomPaint` bbox canvas, team dots and labels, last-seen age, refresh, and empty/error states; no new package.
- [x] 2B.5 Sabotage: `AdminSabotageScreen` for grant imposter, 1-3 zone selection, inject/cancel with reason, and force-resolve/fail meltdown.
- [x] 2B.6 Audit/export: `AdminAuditScreen` for `rpc_admin_audit` and `rpc_admin_standings`, ranked CSV with quote/comma escaping, copy and web download.
- [x] Routes/tiles: teams, volunteers, stations, live map, sabotage, and audit enabled in `admin_home_screen.dart` and `staff_app.dart` behind the admin role; corrections stays locked.

Checks: `flutter analyze` clean; `flutter test` passing; `dart format --set-exit-if-changed` clean; `deno check --node-modules-dir=auto` clean for `admin-staff`. `supabase/tests/022_admin_console.sql` has 49 assertions and is **unrun** because the shared local Supabase stack is in use by the lootbox lane. No `supabase db reset` or `supabase test db` was run.
