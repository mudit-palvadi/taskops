# Task Ops 5 — Memory

**Role:** progress log. What changed and what is true now. Read this first.
**Owners:** product → `PRD.md` · rules → `Rules.md` · structure → `ARCHITECTURE.md` · plan → `Phases.md`

---

## Latest change

**2026-12-08** — Lootbox spawns are locked to a `lootbox_zone_labels` config list. The demo lists the
**25 zones Z11…Z76** and spawns **9 or 13 boxes**, all inside that set; the slot reset re-spawns under
the same lock. Zone labels are now stable across clipping: the generator frames the hex grid on the
event's `campus_bbox` and labels cells from the full grid, so the demo's 37 clipped zones keep their
campus names (`Z09`, `Z11`, …) instead of being renumbered. Migration
`20261208130000_a_lootbox_zone_labels.sql`; `029_lootbox_zone_labels`; suite **601** assertions.
**2026-12-08** — Admin live map now labels **every hex zone** with its `Z01…` name. The label sits on
the zone polygon, uses collision-free placement so none are dropped, and stays under the lootbox,
riddle, station, and team markers. Staff analyze clean, **108** tests pass.
**2026-12-08** — Admin staff console can now **delete a station** and **delete a volunteer**.
Station delete goes through `rpc_admin_delete_station`; if the station has linked riddles the
confirmation removes those riddles and their dependent sessions/claims/reveals too, with an audit
row and public refresh. Volunteer delete goes through the `admin-staff` Edge Function: the auth user
and staff row are removed, admin accounts are refused, and the action is audited. The demo now has
**three admin logins** — `admin@taskops.com`, `admin2@taskops.com`, `admin3@taskops.com` — all with
`TaskOpsAdmin2026!`, seeded by `20261208121000_a_three_admins.sql`. This is a shared test credential;
rotate or remove it before a public event (PI-26). Migration
`20261208120000_a_admin_delete_station.sql`; `20261208122000_a_station_delete_unassign_volunteers.sql`;
Edge Function `admin-staff` v3; Pages deploy `8ff4f8d4`; staff tests **108** passing. Verified remote: all three admin logins succeed, a
throwaway volunteer was created and deleted, and a station with one linked riddle returned
`station_has_tasks` without cascade then deleted both rows with cascade. A station with an assigned
volunteer retires that volunteer (inactive, unassigned, passcode cleared) before deleting the
station; the guard prevents activating an unassigned volunteer until they are reassigned.

**2026-12-08** — Player map can zoom one level further out (`campusMinZoom` 15.5) while the pan
bounds stay at the campus plus the small margin. The outside mask is now opaque, so the extra
zoomed-out area stays black instead of revealing more of the surrounding map. Player analyze clean,
**251** tests pass.
**2026-12-07** — Hex zones are now clipped to the event owner's supplied **play-area outline** instead
of the surrounding bbox. `generate_zone_grid_polygon(event_id, boundary, 80)` clips every hex cell
that touches the boundary, so no zone geometry extends outside it; the demo drops from 102 to
**37 zones** (19 lootboxes). Migration `20261207180000_a_campus_boundary_zones.sql`; `021_hex_zones`
asserts no zone extends outside the boundary. Suite **596** assertions green.
**2026-12-07** — DB tests opt the session, staff-passcode, and exit-riddle fixtures out of the new
random gate default: their tasks now set `gate_id = null` explicitly, so `rpc_open_riddle` no longer
fails with `gate_required`. Suite **596** assertions, three consecutive green runs.
**2026-12-07** — Station creation and editing now uses a **map picker** instead of manual latitude
and longitude fields. The dialog shows the selected point and opens a full-screen campus map; tapping
the map moves the green station pin (clamped to the campus bounds), and `Use location` returns it to
the dialog. Without a Mapbox token the picker falls back to the tappable campus canvas. Verified
signed-in on Pages: choosing a point moved the dialog coordinates from `12.842882, 80.154544` to the
tapped point. Deployment `2e1b9bc0`. Staff tests **105** pass.

**2026-12-07** — Admin live map now draws **everything**: zone boundaries and blackouts,
**every lootbox** (available / rare / looted), exact riddle points with their zone, volunteer
stations, and team positions. Layer chips toggle each set; the Mapbox token is now baked into the
Pages build. Migration
`20261207120000_a_admin_map_overlays_and_gates.sql` adds `rpc_admin_map_features` and the gate
defaults: **every lootbox** is gated, and **every riddle has a 70% chance** at creation. The 34
existing demo boxes were backfilled gated; the demo fixture explicitly gates riddle 2 (the revealed
riddle) and leaves riddle 1 ungated so both flows are visible. Pages deploy `8580c8f7` serves the
overlay build.
**2026-12-07** — Radar purchase limit removed: `items.purchase_limit` is null for radar, so the buy
sheet no longer shows an owned-of-limit row or returns `purchase_limit_reached`. Migration
`20261207130000_a_radar_no_purchase_limit.sql` also restores one radar to teams that used theirs
before the no-consume migration. pgTAP `013_shop.sql` asserts a repeat purchase. Both radar
migrations are applied to the remote TaskOps project with `supabase db query --remote`; `supabase db
push` stays blocked because the remote migration history has versions missing from this repo.
**2026-12-07** — Added `docs/screens.md`: a pure inventory of the player and staff screens,
sub-states, sheets, dialogs, and popups with what each does; no routes, design tokens, or code map.
**2026-12-07** — Radar rework: the map HUD ticks its remaining seconds, sits in the bottom-left
corner, and a bought radar is no longer consumed — every scan is active for 30 seconds and a new
scan is refused while the current one is live. The shop shows **Unlimited uses** instead of a used
state. Migration `20261207121000_a_radar_unlimited_uses.sql` keeps the radar qty at one; pgTAP
`013_shop.sql` covers the repeat use. Player **251** tests, analyze (infos only) and format clean;
DB suite **587** assertions.
**2026-12-07** — Player UI flow restructure: shared bottom nav (HOME / MAP / SHOP / RANKS),
value-only status chips, home shell, riddle timer header + lime arrived/CTA, claim team/riddle rows,
map legend + radar purchase/use sheet, shop/rankings chrome + RUSH FEVER, imposter/lootbox/meltdown
chrome, podium event-complete, and the crewmate/DEPLOY login. Checkpoint `fe87bd1` carries the
Mission Console theme and CC0 sprites; the structural flow is uncommitted on `ui/design-system`.
Player **250** tests; analyze (infos only) and format clean. Zone/riddle numbering, named zone
chips, and a camera SCAN SITE remain out: the first two are PRD P-05/P-06 changes, the last has no
player scanner.
**2026-12-07** — Admin console additions: per-team **Reset state** (points, energy, progress, claims,
inventory, reveals, position; releases claimed lootboxes; login/name stay), volunteer creation now
accepts an explicit **email + password + station** (blank password still generates), the audit feed
resolves **staff actor names** so `riddle.exited` shows the volunteer who entered the code, and
lootbox spawning is now **one box per 2–3 random zones** (34–51 boxes, every fifth rare). The slot
reset re-rolls the lootbox set. Migration
`20261206200000_a_admin_team_reset_lootbox_random.sql` and
`20261206201000_a_slot_reset_respawn.sql`; DB **576** assertions; staff **100** tests. Applied to the
remote demo, `admin-staff` v2 deployed, Pages redeployed; the demo now spawns **34** boxes (6 rare).
**2026-12-07** — **Slot reset** is live in the admin console: Event phase → **Reset for next slot**
archives the current slot, clears play state, returns fixed lootboxes to `available`, resets every
team to 0 points and the chosen starting energy, sets the next `starts_at`, and returns the event to
lobby. Slot archives are listed and downloadable as JSON. Migration
`20261206190000_a_slot_reset.sql` adds `events.current_slot`, `event_slot_archives`,
`rpc_admin_reset_slot`, and the archive-read RPCs. DB suite **543** assertions; staff **98** tests.
The migration is applied to the remote demo (still slot 1, no archives yet).
**2026-12-07** — **Released `v0.0.14-alpha`** (tag at `ed231b7`): Codemagic build **#17** finished
green and uploaded version code **1017** to the Play **alpha** track (release status completed). The
migration `20261206173000_a_reactor_shield_scope` is applied to the remote demo, and a live
`rpc_event_snapshot` call from the Demo Team returns 200 with the new wrapper.
**2026-12-06** — Team surfaces no longer show zone numbers: the player map label layer is gone, the
area sheet and riddle header drop the `Z##` title/chip, the blackout card shows a count, and the
imposter reviews zones by count instead of numbered chips. Zone selection stays map-only; selected
zones render with an opaque dark-grey fill and a white edge, and the picker bar is a full-width
count plus two buttons inside `SafeArea` (fixes the narrow-phone vertical text). Reactor meltdowns
now spare the imposter and any team with an active Sabotage Shield. The shield is spent at start,
its team sees a shield-used alert instead of the meltdown, and cannot clear sites; the penalty and
payout pot exclude spared teams. Migration `20261206173000_a_reactor_shield_scope.sql` adds
`meltdowns.spared_team_ids`, the shield-used team fields, the consume/guard triggers, and the scoped
snapshot. DB: **503** assertions; player: **231** tests.
**2026-12-06** — Staff web is live on Cloudflare Pages at **https://taskops-staff.pages.dev**
(project `taskops-staff`, direct upload, production branch `main`, deployment `9d3defa5`). One build
serves both roles. Verified from a clean session over HTTPS: admin sign-in and console, volunteer
sign-in with station and rotating passcode, live teams feed, and the sabotage zone list. The admin
live map still needs a public `MAPBOX_ACCESS_TOKEN` at build time; the staff CI workflow now passes
that secret into the web builds. Pages upload remains a manual `wrangler pages deploy` until CI has a
`CLOUDFLARE_API_TOKEN`.
**2026-12-06** — **Released `v0.0.13-alpha`** (tag at `60d7f0c`): Codemagic build **#16** finished
green end to end and uploaded version code **1016** to the Play **alpha** track (release status
completed, AAB sha256 `e8a5cc2f…`). This replaces the failed v0.0.12 build, whose Codemagic failure
was a timing-sensitive test: it asserted `elapsedSeconds == 0`, but the slower CI machine recorded
1 s. All three gate solve tests now accept a bounded elapsed time; the full local suite (230 tests)
passes. Device verification of the stripes, countdown, and gate UI is still pending.
**2026-12-06** — `v0.0.12-alpha` tagged at `af7546f`; Codemagic build **#15** (version code
**1015**) is queued. The tag carries the P-12 gate mini-games, the 4–5-zone rotating blackouts with
red stripe rendering, the home countdown, map-only sabotage zone selection, and the 80 m grid.
Player is **230** tests; DB rotations fixture is green.
**2026-12-06** — P-12 gates are implemented: deterministic code-debug, wire-routing, and terminal
mini-games, a `/gate` route, `rpc_gate_passed`/`rpc_lootbox_gate_passed` wiring, and gate entries
from gated tasks and lootboxes. The volunteer demo remains **ungated**. Rotating blackouts are
re-enabled and now block **4–5 random zones** per 20-minute slot for 3 minutes; blocked zones render
with red diagonal stripes on the map and the home shows the countdown.
**2026-12-06** — Rotating blackouts are **paused for the volunteer demo** as well: the remote
`rotation_zone_count` is `0`, all demo rotation rows were cleared, and `seed.sql` writes `0` with a
comment to restore `2` later. The rotation code/tick, home timer, and map blackout rendering stay
in place for when it is re-enabled; no blocks will be generated while the count is zero.
**2026-12-06** — Mini-game gates are **paused** for the volunteer demo. The demo tasks and lootbox
gate flags were removed remotely and `seed.sql` has no demo gates, so both riddles open normally.
The gate mini-game work stays isolated in its worktree; the home blackout timer, 80 m / 102-zone
grid, rotation tick, and map-only sabotage picker remain.
**2026-12-06** — Rotating blackouts: `20261206154840_a_zone_rotations` adds `rotation_index`, a
one-per-slot unique index, and `tick_rotations()`. Every 20 minutes two zones are chosen
deterministically (weighted toward task-heavy zones) and blocked for 3 minutes; the public topic gets
`blackout.changed`. Rotation blocks have no shield/imposter exemption: a check-in trigger raises
`zone_blocked` and new task reveals are skipped. The home shows the next/active countdown.
The demo grid is now **80 m / 102 zones**, the demo has **102 lootboxes**, and sabotage zone
selection is **map-only** (no numbered list). Gate mini-games are being added separately.
**2026-12-06** — `v0.0.11-alpha` tagged at `f58b25b`; Codemagic build **#14** (app index 14, version
code **1014**) is building. The tag carries the cached-first shop, map, and leaderboard. Follow-up
`6e7449f` ignores a corrupt persisted snapshot instead of failing the screen; the app binary is
otherwise unchanged.
**2026-12-06** — Snapshot cache: `CachingSnapshotRepository` now keeps the last snapshot in memory
(`latestCached`) in addition to the persisted copy. Shop, map, and leaderboard paint the cached
snapshot immediately and refresh in the background, so returning to those screens no longer starts
with a loader. Sign-out clears both copies. Map uses the cached snapshot for its first frame and
then applies the fresh fog/positions; shop shows an offline banner when it is serving saved data.
Player is **203** tests.
**2026-12-06** — `v0.0.10-alpha` tagged at `137ec98`; Codemagic build **#13** (app index 13, version
code **1013**) is building. The tag carries the 2-second position flush, all-zone batch fog visits,
and the immediate map refresh. The follow-up `4357a78` fixes the fresh-seed `lootbox_spawns` insert;
the app binary is unchanged.
**2026-12-06** — Fresh-seed fix: `lootbox_spawns` is now inserted with `on conflict` after the hex
grid is generated. The earlier `update` assumed the row already existed, so `supabase start` failed
with `lootbox_spawns_not_configured`; the CI DB job caught it. The remote demo was unaffected because
its row already existed. No app behavior changed.
**2026-12-06** — Fog now clears while walking instead of after two or three reloads. The location
tracker flushes a pending batch every **2 seconds** instead of waiting for ten fixes; `rpc_report_positions`
records every zone crossed in a batch and returns the newly visited `visited_zone_ids`; the home and
map refresh when that list is non-empty even when the final zone is unchanged. Applied as remote
migration 39 (`20261206125759_a_fog_batch`); player is **197** tests, DB test 024 is **15**
assertions (suite **473**).
**2026-12-06** — `v0.0.9-alpha` tagged at `6595434`; Codemagic build **#12** (app index 12, version
code **1012**) is building and will upload to Play `alpha`. The tag carries the reactor-meltdown
alert/red map, the P-19 manual site-code sheet, and the 70-zone lootbox spread. Webhook `create`/
`push` deliveries returned 202.
**2026-12-06** — Demo lootboxes now cover the full VIT Chennai grid: one box at every hex center
(**70** total; 56 common, 14 rare, with every fifth zone rare). The remote demo has all 70 available.
`seed.sql` now generates `lootbox_spawns` from the zone centers after the hex grid is created, so a
reset reproduces the spread; the 40 m claim radius and drop weights remain demo placeholders in
`PRD.md` §8.
**2026-12-06** — Reactor meltdown P-18/P-19 (player): when the snapshot gains an active meltdown,
the app raises a full-screen red alert from any screen (including an open riddle), then opens the
map in meltdown mode after 3 seconds. The map detaches zones, riddles, flags, lootboxes, and radar;
paints the campus red; shows only the team puck and the two reactor sites with live red/green state;
and displays the site count, countdown, and current penalty. Tapping a site opens the P-19 fallback
sheet: distance, state, and a field for the code printed under the site QR. `rpc_confirm_meltdown_fix`
is wrapped in `MeltdownRepository`; the map refreshes after a fix and leaves meltdown mode when the
server resolves or fails it. The client also refreshes at `expires_at` in case a broadcast is missed.
The demo `meltdown_sites` config now points at the Tennis Court and Academic Block 3 instead of the
Bangalore placeholder points. Player is **196** tests.
**2026-12-06** — Reset the Demo Team play state for a clean demo: 0 points, 100 energy, both tasks
incomplete and revealed, no active/paused sessions, no claims/check-ins or score/energy history,
no shop items/purchases, radar scans, lootbox claims, positions, or zone visits; imposter/shield/
sabotage/meltdown state cleared. The three seeded lootboxes are available and the temporary Z43 test
box is removed. The Demo Team login is preserved. The map starts fully fogged until the app reports
a position.
**2026-12-06** — `v0.0.8-alpha` tagged at `0c3dade`; the GitHub `create`/`push` webhook returned
202. Codemagic is the release path (the local manual APK build was stopped). The tag carries the
fog-of-war map, exact-point completion flags, and the high-contrast self marker. Expected Codemagic
build #11 at version code **1011**, uploading to Play `alpha` on success.
**2026-12-06** — Map markers: a completed task no longer fills its whole zone; the zone returns to
normal and a flag glyph marks the task's exact completion point. The team's own position marker is
now bright amber with a white halo and dark stroke so it stays visible on the night basemap.
**2026-12-06** — Fog-of-war map: `zone_visits` records the first position inside a zone from
`rpc_report_positions` (backfilled from existing positions). The snapshot now returns `explored` per
zone and suppresses `has_unread_riddle` until the zone is visited. Unexplored zones render with a
cloudy overlay and no label; normal map taps no longer open the zone/riddle sheet. The zone picker
still shows and selects all zones. DB is **470** assertions in 24 files; player is **187** tests.
**2026-12-06** — `v0.0.7-alpha` tagged at `ec4c6b6`; GitHub `create`/`push` webhook returned 202. The
tag carries the lootbox release (and the merged admin console code); Codemagic build #10 is the
expected release at version code **1010**, uploading to Play `alpha` on success. Dashboard
confirmation was unavailable because the paired browser was offline.
**2026-12-05** — Lootboxes (PR #45) and the admin console (PR #46) are merged. The remote is at
**36 migrations** and the demo has **3 available lootboxes** (2 common, 1 rare) from the demo config;
`admin-staff` and the updated `admin-teams` Edge Functions are deployed and active. The player
`0.0.7-alpha` APK (version code 1010) is built with the P-11 lootbox UI and the staff web build now
contains the admin console. Tests: player **187**, staff **85**, DB **458** assertions in 23 files.
**2026-12-05** — Lootboxes (B): migration `20261205160000_b_lootboxes` adds `lootboxes.gate_id`,
claim `idempotency_key` + partial unique index, `lootbox_gate_passes`, `spawn_lootboxes` and audited
`rpc_admin_spawn_lootboxes`, `rpc_lootbox_gate_passed`, `rpc_open_lootbox`, and the expanded
`rpc_event_snapshot` lootbox block (tier/distance/radius/in_range/gate/holder/claimed_at). The player
gets `LootboxRepository`, the P-11 sheet, lootbox-first map taps, the in-range banner, and a refresh
after the sheet. The demo seed calls `spawn_lootboxes` and creates **3** boxes (Tennis + AB3 common,
one rare) with **demo placeholder** 40 m radius and common 75/20/5, rare 55/35/10 weights. Local:
`flutter analyze` clean, **187** player tests, `023_lootboxes` **66** assertions, full DB suite
**408** assertions in 22 files after a reset, **35** migrations. Not pushed or deployed to remote.
**2026-12-05** — `v0.0.6-alpha` tagged at `0505f3f`; Codemagic build #9 started automatically from
the GitHub webhook and finished in **8m 40s**. Version code **1009** (AAB 83.18 MB) was uploaded to
the Play `alpha` track (`Status: completed`). The tag carries the lost-team exit, the 70-zone hex
map, night style, and radar overlay. Lootboxes and the remaining admin console are not in this tag.
**2026-12-05** — Event-feedback batch deployed: PR #43 (`rpc_exit_riddle`) and PR #44 (hex zones,
night style, radar overlay) are merged. The remote project is at **34 migrations**; the demo has
**70 hex zones** with the two tasks on `Z33`/`Z34`, and the Demo Team's active session/login was
preserved. A local release APK `0.0.6-alpha` (version code 1009) is built with the Supabase and
Mapbox defines for adb testing. Player tests are **174**; DB suite is **342** assertions in 21 files.
**2026-12-05** — Player map: the Mapbox Standard style now uses the `night` light preset, hex zones
render with `Z01…` labels, and using a radar opens the map instead of a list sheet. The shop passes
the captured team positions and server expiry into `/map`; the map draws a colored marker and team
name for every returned team, shows a radar banner, and removes the markers at expiry while keeping
the map open. Player tests are **174**; DB suite **342** assertions in 21 files.
**2026-12-05** — The demo map data moved from 17 named POI zones to a hexagonal grid. Migration
`20261205140000_a_hex_zones` adds `generate_zone_grid_bbox(event_id, bbox, cell_edge_m)`, which
builds `ST_HexagonGrid` cells over the VIT Chennai bbox (80.1507363, 12.8385517 to 80.1621227,
12.8475158), stores them unclipped in 4326, and labels them `Z01…` in row order; the 100 m cell
edge is a placeholder. The seed now generates the grid and keeps the two tasks and stations at the
old Tennis Court (12.8429386, 80.1531055) and Academic Block 3 (12.8438682, 80.1548591)
coordinates, assigning each task to the nearest hex. `021_hex_zones` covers the generator. Applied
to the remote (34 migrations); the demo now has 70 hex zones and tasks `Z33`/`Z34`, without a full
seed reset.
**2026-12-05** — Lost-team exit: new `rpc_exit_riddle` uses the same pause/void/interval path as
`rpc_unlock_riddle` but skips the station check, so any active volunteer's current passcode can stop
the clock and let the team open another riddle. It is audited as `riddle.exited`; the station-scoped
pause is unchanged. The player's passcode sheet now offers **Leave riddle** (any volunteer) and
**Pause with station volunteer**. DB suite was **335** assertions in 20 files before the hex
migration; player **167** tests before the map additions.
**2026-12-05** — Reset the remote demo play state for scoring: Demo Team is back to 0 points and
100 energy; both tasks are incomplete; the imposter/shield/sabotage/meltdown state, shop
purchases/items, claims, sessions, and radar scans are cleared. The team auth row and task reveals
were kept, so the player stays logged in and both riddles remain available. The event is `live`.
**2026-12-05** — Codemagic tag trigger fixed and `v0.0.5-alpha` tagged at `cd8daba`. The taskops app
had no GitHub webhook ("No deliveries yet"); recreating it from Settings → Webhooks restored
automatic triggering. GitHub now reports hook 720991260 active for `create`, `push`, and
`pull_request`; the tag deliveries returned 202 and Codemagic build #8 started from the webhook
(no manual Build tag) and finished in 12m45s. Version code 1008 (`0.0.5-alpha`) uploaded to the Play
`alpha` track (AAB 83.13 MB). The build carries the VIT POI map, the shop use UI for shield/radar, and
the QR auto-close after scoring. Local checks: player 164, staff 58, DB 310/19, and a debug APK build
with AGP 9.1.1. On this machine the local APK build only resolves Mapbox while
`~/.gradle/init.gradle` is bypassed: it forces `PREFER_SETTINGS`, which hides the Mapbox Maven repo.
The staff web build is ready at `app_staff/build/web` and was verified by signing in as the demo
volunteer; it is served locally on port 8080. The player release APK (version code 1008, upload
certificate) and the debug APK are ready at `app_player/build/app/outputs/flutter-apk/` with the
Supabase and Mapbox defines for adb testing.
**2026-12-05** — PR #42 merged (`9d53bea`): the VIT map viewport and dark campus mask, 17 named POI
zones, and the QR auto-close after scoring. Local `main` is pulled. Player tests are **164**; staff
tests are **58**; the DB suite is **310** assertions. The remote demo now has both tasks completed
from the verification run.
**2026-12-05** — Basic score loop verified end to end: the player opened a riddle, a volunteer
paused it with the rotating passcode, the player completed it and showed the QR, the volunteer
looked up the claim and scored it, and the player's QR now closes itself when the snapshot shows the
task completed (it previously waited for a manual back press). Home and leaderboard showed the
award. Player tests are at **164**.
**2026-12-05** — Player map viewport: the map opens centered on VIT Chennai
(12.8428815, 80.1545436), pans only within the OpenStreetMap campus outline plus a small
margin, and paints the area outside the campus with a dark mask. The blue puck remains the shared
GPS fix. The demo event now has 17 named POI zones built from real OpenStreetMap footprints
(Academic Blocks 1–4, Cricket/Running/Tennis/Basketball/Football, North Square, Gazebo, Library,
Administrative Block, Swimming Pool, Hostel D2, VIT Pond, MG Auditorium); the 2 demo tasks moved to
the Tennis Court and Academic Block 3. Zones are polygons, not hexes, and the campus between them is
neutral. Map tests are 26; local `supabase db reset` and the remote demo update both pass.
**2026-12-04** — Shop use UI: an owned shield or radar now has a **Use** action. The shield shows its
active expiry; the radar returns the captured team list in a 30-second sheet. The shop repository
uses `rpc_use_item` for both. Player tests are at **162**.
**2026-12-04** — Radar and shield purchase limits (`20261204150000_a_radar`): each team may buy one
radar and one shield. Using the radar writes one active `radar_scans` row for **30 seconds** and
returns the positions captured at use time; the item is then gone and cannot be rebought. `013`
covers both purchase limits, the 30 s expiry, the returned team positions, and the active scan.
310 DB assertions in 19 files. Applied to the remote (32 migrations); the smoke test returned
`effect=radar`, 1 team, and a 30 s expiry. The shop use UI landed separately; B's map overlay
remains.
**2026-12-04** — Admin map reads (`20261204140000_a_admin_map_reads`):
`rpc_admin_positions(event_id, updated_since)` returns the latest team positions for B's live map;
`rpc_admin_meltdown(event_id)` returns the latest meltdown and both site QR codes for P-19. Both are
admin-only, pull-based reads. PI-27 is resolved server side; 306 DB assertions in 19 files.
Applied to the remote (31 migrations); the smoke test returned 1 position and 2 meltdown QR sites.
**2026-12-04** — Imposter marker expiry (`20261204130000_a_imposter_expiry`): the one-minute tick
resolves an expired zone block and clears `teams.is_imposter`; `resolve_meltdown` clears the same
marker on success or failure. An admin cancel returns the power and keeps the marker. `014`/`015`
cover the zone-block and meltdown paths; 296 DB assertions in 18 files. Applied to the remote
(30 migrations).
**2026-12-04** — Volunteer claim scoring and admin core: the staff web can scan the finish QR
or type the claim code, preview team/task/elapsed, enter quality and 0–100 volunteer points, and
redeem; the server is authoritative. The volunteer home shows the server-synced rotating passcode,
and the admin console enables phase control, claim scoring at any station, and passcode
view/force-rotate. `rpc_claim_lookup` now accepts either the short code or the scanned claim id and
returns the event phase, multipliers, and projected base score; `rpc_redeem_claim` rejects invalid
points/quality, locks the claim row so concurrent redeems cannot double-award, and keeps replay
idempotent across a later blackout. Phase changes carry the expected current phase, and passcode
cards subscribe to the staff topic for force rotations. 58 staff tests and 290 DB assertions in 18
files pass; `0029_b_staff_claims` is applied to the remote.
**2026-12-04** — PR #32 merged as `556f802`: Mapbox 3.36.1, the map screen/cubit/surface, the
zone picker, public-topic invalidations, publishable-key enforcement, and GitHub build artifacts.
`player` and `staff` are green on `main`; the real-token map/device and two-client blackout checks
remain.
**2026-12-04** — Post-event archive (5.8): `event_archives`, `build_event_archive`,
`rpc_admin_archive_event(event_id, event_name)`, and `rpc_admin_event_archive(event_id)`. The
archive snapshots the event, standings, config, ledgers, sessions, claims, shop/loot/radar,
sabotage/meltdown, and blackouts; the RPC then deletes the play rows and keeps the event, teams,
tasks, zones, stations, staff, config, and audit log. `017_archive` covers the guards, payload,
truncation, idempotency, and admin-only read. 262 DB assertions in 17 files. `0028_a_archive` is
applied to the remote (28 migrations); the demo payload builds at 11.5 KB.
**2026-12-04** — Backup and restore drill (5.6): `scripts/backup.sh` writes data or full
custom-format dumps with optional AES-256 encryption; `scripts/restore-drill.sh` restores a full
dump into a blank scratch database and checks the counts; `.github/workflows/backup.yml` runs
hourly data dumps (00:00 UTC full) while `BACKUP_ENABLED` is true. The local drill and CI run
47187773843 restored the seed and auth data with matching counts; the CI drill skips the remote
job. Setup is in `docs/BACKUP.md`; PI-04 is resolved.
**2026-12-04** — 1A hardening (`0027_a_hardening`): the same-site fix race returns
`site_already_green`, reactor starts take an event-scoped advisory lock, the tick honours the
configured `expires_at`, force-resolve audits `admin.meltdown_resolved`, zone-cancel matches the
sabotage start/end window, and a `game_config` trigger validates the two site coordinates. PI-28 to
PI-34 are resolved; PI-27 (site QR print) remains B's. 242 DB assertions in 16 files; 136 Flutter
tests; analyze and format clean. `0027_a_hardening` is applied to the remote (27 migrations).
**2026-12-03** — Renamed the Supabase build key to `SUPABASE_PUBLISHABLE_KEY` across the player and
staff bootstraps, Codemagic, and the docs. The `mapbox` Codemagic group now holds
`MAPBOX_ACCESS_TOKEN`; B's map PR wires it into the release build. The Edge Function's runtime
`SUPABASE_ANON_KEY` is Supabase-managed and unchanged.
**2026-12-03** — Codemagic now publishes tag builds to the Google Play **closed testing** track
(`--track alpha`, Play track “Closed testing - Alpha”), not internal. Promoted and submitted
`0.0.3-alpha` (version code 1004) to the closed testing track; Play is finishing its pre-review
checks, then sends it to review. The internal track still has 0.0.3.
**2026-12-03** — Codemagic tag build #4 finished: format/analyze/136 tests green, AAB 54.4 MB;
published `0.0.3-alpha` (version code 1004) to the Google Play internal track. Play upload log:
`Successfully published App Bundle to Google Play track internal`.
**2026-12-03** — Tagged player `v0.0.3-alpha`: applied `20261203140000_a_shop`,
`20261203160000_a_sabotage`, and `20261203170000_a_meltdown` to the remote (26 migrations),
synced the demo item costs/shop/sabotage/meltdown config and the missing 100 demo energy. Clean
`db reset` plus 15 files / 228 DB assertions; 136 Flutter tests; analyze and format clean. The tag
carries shop, sabotage, meltdown, and persistent login; the map is not in this release.
**2026-12-03** — PR #32 review fixes: map expressions use CSS colour strings; `MapCubit` refreshes
on position reports (zone, arrival, and reveal changes); a non-`pk.` Mapbox token is rejected at the map gate;
GitHub Actions injects the build secrets and uploads the APK/staff web artifacts. 161 Flutter tests.
**2026-12-03** — Supabase key naming: client builds read `SUPABASE_PUBLISHABLE_KEY` (the
`sb_publishable_...` key) instead of `SUPABASE_ANON_KEY`; Codemagic and the local
`dart_defines.json` use the same name. The Flutter client already passed it as `publishableKey`.
**2026-12-03** — Player persistent login: the Supabase session is restored at startup behind a
splash; a transient profile failure keeps the session; an invalid or removed team signs out.
136 Flutter tests.
**2026-12-03** — 1A.9 meltdown: reactor start, two site QRs, proximity/freshness, success payout,
failure penalty/bounty, tick/cron, event-scoped snapshot, P-16 reactor. 228 DB assertions in 15
files; 129 Flutter tests. Demo config uses 480 s/40 m/90 s/`each`/`points` as placeholders.
**2026-12-03** — Realtime invalidations now cover event-wide changes: `SnapshotEvents` subscribes
to both `ev:{eventId}:team:{teamId}` and `ev:{eventId}:public`, so phase changes and
sabotage/meltdown blackouts refresh every client. Blackouts no longer wait for the next pull.
**2026-12-03** — Map foundation: pinned `mapbox_maps_flutter` 3.36.1, added the
`MAPBOX_ACCESS_TOKEN` build define and no-token placeholder, zones/self/accuracy, arrived pins,
flags, lootbox markers, blackout styling, zone sheet taps, and `/map?mode=zone_pick` selection. The
render model and cubit are covered through an injected fake surface; 145 Flutter tests passed at
the time. PR #32 merged on 2026-12-04; real tiles/device checks remain.
**2026-12-03** — 1A.8 imposter/sabotage: `rpc_use_imposter` zone block, admin inject/cancel,
sabotage blackouts, shield/imposter scoring exemption, `team.sabotage` snapshot, and the P-16 UI.
188 DB assertions in 14 files; 124 Flutter tests. The demo config uses 20/600/3 as placeholders.
**2026-12-03** — 1A.7 shop/energy: the `items` catalog, `rpc_purchase`, `rpc_use_item` with
idempotent item uses, task energy award/void reversal, snapshot `purchase_limit`, admin check-in
energy, and the shop/hint UI. 154 DB assertions in 13 files; 107 Flutter tests. Item costs, task
energy, and shield duration are demo placeholders.
**2026-12-03** — Released player `v0.0.2-alpha`: applied `20261203120000_a_staff_passcode` and the
demo `staff_passcode_*` config to the remote (23 migrations), then pushed the tag. Codemagic builds
and uploads the signed AAB to the internal track.
**2026-12-03** — GitHub Actions recovered; the player, staff, and db workflows are green on `main`
through the 1A.12 merge. The outage-era PRs remain locally verified; normal CI is back.
**2026-12-03** — Codemagic manual/branch builds are check-only: the tag resolver writes
`RELEASE_BUILD=false`, and the signing, AAB, and `google-play` publishing steps skip. `v*` tags
still resolve the version and upload to the internal track. `docs/RELEASE.md` documents the
behavior.
**2026-12-03** — 1A.12 staff passcode: `staff_passcodes` + event epoch, `rpc_staff_passcode`,
`rpc_admin_rotate_passcode`, `rotate_staff_passcodes` cron, and the `rpc_unlock_riddle` station
scope/audit/rate limit. Passcode failures return `{error}` so the attempt counter commits. 117
database assertions in 12 files; 88 Flutter tests.
**2026-12-03** — Applied the two staff migrations to the remote: `20261203090000_a_staff_station_required`
and `20261203091000_b_staff_profile`. The remote is at 22 migrations; `rpc_staff_me` returns the demo
volunteer's station and the admin's null station, and the station invariant is enforced.
**2026-12-03** — Staff auth closes the profile and station-scope gaps: `rpc_staff_me` returns the
active staff row and station, sign-in/restore reject inactive, team, or unassigned accounts, and the
app signs out on an external Supabase sign-out. The `staff_volunteer_station_required` invariant
keeps a volunteer's station non-null. 38 staff tests pass; the merged DB suite covers 90 assertions
in 11 files.
**2026-12-03** — Gate pass RPC: `rpc_gate_passed(task_id, elapsed_s)` records the server-side
unlock idempotently; the existing `rpc_open_riddle` guard now has its writer. 76 database
assertions pass; Flutter is unchanged at 88 tests.
**2026-12-03** — Admin read surface: `rpc_admin_events`, `rpc_admin_teams`, `rpc_admin_checkins`,
`rpc_admin_standings`, and `rpc_admin_audit` are live, admin-guarded, and documented in
`split.md` §4.8. The admin console can list events, teams, check-ins, standings, and audit rows.
72 database assertions pass; Flutter is unchanged at 88 tests.
**2026-12-02** — Gate 0 map interface: `LocationService` gives the map a shared `fixes`/`latest`
feed without its own GPS; `GameSnapshot` now exposes `zones[].geom`, `blackouts`, `meltdown`,
`lootboxes`, `shop`, and `TeamHeader.shieldUntil`; the handoff and remaining blockers are in
`docs/B_HANDOFF.md`. 88 Flutter tests pass.
**2026-12-02** — Staff model approved by A + B: admin full-control dashboard; volunteer
station-scoped claim scoring plus a personal rotating passcode (station-scoped; an admin code works
anywhere; pauses are audited). Codes rotate every 5 minutes; grace/format remain open. One station
per volunteer, many volunteers per station; the admin creates, assigns, and deactivates volunteers;
typed claim-code fallback retained. Implementation is blocked on 1A.12.
**2026-12-02** — Staff web auth: email/password sign-in, role from the active staff row loaded
through `rpc_staff_me`, session restore, sign-out, and a GoRouter auth gate with separate
`/volunteer` and `/admin` surfaces and role guards. Non-staff sessions are cleared and auth errors
distinguish bad credentials from network failure. 28 staff tests pass; `staff.yml` runs format,
analyze, tests, and both web builds on Flutter 3.47.8.
**2026-12-02** — Scheduled event phases: `advance_event_phases` plus the `taskops-advance-phases`
pg_cron job (every minute) advances lobby → live → rush → frozen from the event times; each change
is audited and broadcast. Published stays admin-only; paused is left alone. The demo has no end
time, so it stays live. 66 database assertions pass; Flutter is unchanged at 85 tests.
**2026-12-02** — Offline snapshot cache: every successful snapshot is persisted, a failed fetch
falls back to the last snapshot marked stale, the home shows an offline banner, and sign-out clears
the cache. 85 Flutter tests pass.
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

- `app_player` has a login screen with persisted Supabase session restore (splash on startup; a
  transient failure keeps the session; an invalid or removed team signs out), auth cubit, snapshot
  model, `HomeCubit`, a riddle-list home, a server clock, the VIT map viewport, the riddle
  screen, a leaderboard screen, the shop with shield/radar/hint use, the sabotage screens, the zone
  sheet, and settings with sign-out. The player map uses a fixed VIT Chennai camera, bounded
  panning, and a dark campus mask. `flutter analyze` is clean and 164 tests pass.
- A single app-scoped `LocationService` shares the position stream and latest fix; the map reads it
  and never opens its own GPS stream. `GameSnapshot` exposes the zone geometry, blackouts, meltdown,
  lootboxes, shop, and the team shield time.
- The map uses `mapbox_maps_flutter` 3.36.1 with `MAPBOX_ACCESS_TOKEN` from the build environment.
  Without a token it shows the placeholder and never constructs the platform map. It opens
  centered on VIT Chennai, bounds panning to the campus outline plus a small margin, and masks the
  area outside it. It renders 17 named POI zones (normal/revealed/unread/blacked out), own position
  and meter accuracy ring, arrived pins, completed flags, lootbox markers, zone taps → `ZoneSheet`,
  and `/map?mode=zone_pick` selection. The render model/cubit are tested with a fake surface; the
  tile/zone/puck check is manual and the two-client blackout check remains.
- Snapshots are cached locally (`shared_preferences`): a successful fetch replaces the cache; an
  offline fetch returns the last snapshot marked stale; the home shows an offline banner; sign-out
  clears the cache.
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
- Realtime invalidation: `SnapshotEvents` subscribes to `ev:{eventId}:team:{teamId}` and
  `ev:{eventId}:public` after the first snapshot, reloads silently on `outbox` broadcasts, pauses on
  background, and catches up on resume. The broadcast payload is only `{seq}`; all game data stays
  behind the snapshot RPC. Topics are public channels, so a guessed topic leaks nothing.
- The riddle screen opens from any non-completed, gate-cleared task. It runs a display clock from
  the server elapsed, pauses through the passcode sheet, shows the claim QR, and cancels the claim
  when the QR page is left. Redemption closes the riddle via `rpc_cancel_claim` returning
  `redeemed`.
- The tracker subscribes to the app-scoped `LocationService`, which wraps
  `GeolocatorPositionSource` (high accuracy, 10 m distance filter — provisional until the PRD
  position interval is confirmed); it starts after permission. Android foreground permissions are
  declared. A reveal or arrival reloads the snapshot.
- `app_staff` is **web only** (volunteer and admin entrypoints); its Android platform was removed.
  It signs staff in with email/password, loads the role and station from the active staff row via
  `rpc_staff_me` (seeded in `app_metadata.role`), rejects inactive, team, or unassigned accounts,
  restores a session, signs out, and routes by role to `/volunteer` or `/admin` with role guards.
  It also signs out on
  an external Supabase sign-out. The volunteer shell shows the personal rotating passcode, station,
  and claim scan/typed entry; the admin shell enables phase control, claim scoring at any station,
  and passcode view/force-rotate. The remaining admin sections are still placeholders. 58 staff
  tests pass.
- `.github/workflows/player.yml` pins Flutter **3.47.8** and runs format, analyze, test, and a debug
  APK build. `codemagic.yaml` adds a tag-triggered release workflow that uploads a signed AAB to the
  Play **closed testing** (`alpha`) track; manual/branch starts are check-only and skip signing,
  the AAB, and the upload. Setup is in `docs/RELEASE.md`.
- `.github/workflows/staff.yml` checks the staff app on the same pinned Flutter version: format,
  analyze, test, and both web entrypoints.
- `.github/workflows/db.yml` starts the local Supabase stack and runs `supabase test db` for every
  migration or database-test change.
- The pubspec version is **0.0.1-alpha+1**; release tags override the build name/number (the current
  tag is `v0.0.4-alpha`). Android target SDK is 36. The adaptive launcher icon and the 512 × 512
  Play icon are generated from `app_player/assets/icon/app_icon.png`.
- The Supabase project has 33 public tables, PostGIS 3.3.7 in `extensions`, and RLS on every table.
- Thirty-two migrations are applied remotely, latest `20261204150000_a_radar`.
- The staff migrations `20261203090000_a_staff_station_required` and
  `20261203091000_b_staff_profile` are applied to the remote; the staff app can use `rpc_staff_me`.
- The 1A.12 passcode table/functions/cron and the demo `staff_passcode_*` config are applied to the
  remote; the demo volunteer and admin can call `rpc_staff_passcode`.
- The 1A.7/1A.8/1A.9 migrations are applied to the remote; the latest remote is
  `20261204150000_a_radar` (32 total). The local stack is at 33.
- `generate_zone_grid_polygon(event, boundary, cell_edge_m)` frames the hex grid on the event's
  `campus_bbox` so clipped cells keep their full-grid labels, then clips every cell that touches the
  play-area outline; no zone extends outside it. `generate_zone_grid(event, lat, lng, cell_m,
  radius_cells)` still builds a center/radius grid for tests and fallback. The demo seed uses the
  polygon generator with an 80 m edge placeholder.
- `lootbox_zone_labels` (JSON array of zone labels) restricts `spawn_lootboxes` and the slot reset to
  those zones. The demo lists 25 zones and spawns 9 or 13 boxes; without the config every zone is
  eligible.
- pg_cron job `taskops-advance-phases` runs every minute. `advance_event_phases` moves lobby →
  live at `starts_at`, live → rush inside the final 30 minutes, and live/rush → frozen at
  `ends_at`; it audits and broadcasts each change. `published` remains admin-only and paused is
  skipped.
- The remote has a **test-only demo event**: a hex zone grid clipped to the supplied play-area outline,
  2 pre-revealed placeholder tasks (Tennis Court, Academic Block 3), Demo Team
  (`TaskOpsDemo2026!`), and a demo volunteer (`TaskOpsVol2026!`). It has no end time and stays
  live until an admin freezes it. The verification run scored both tasks (220 pts, 110 energy);
  reset the demo play data before a fresh run. The run book is `docs/DEMO_EVENT.md`. The real
  campus zone list and 12–15 riddles are still open.
- `rpc_server_time`, `rpc_event_snapshot`, `rpc_zone_riddles`, `rpc_report_positions`,
  `rpc_open_riddle`, `rpc_unlock_riddle`, `rpc_complete_task`, `rpc_cancel_claim`,
  `rpc_claim_lookup`, `rpc_redeem_claim`, `rpc_gate_passed`, and `rpc_staff_me` are live. Claim
  lookup accepts `p_code` or `p_claim_id` and returns the event phase, multipliers, and projected
  base score; redeem rejects negative/over-100 points and over-long quality text.
- `rpc_staff_passcode`, `rpc_admin_rotate_passcode`, and the `taskops-rotate-passcodes` cron are
  live. `rpc_unlock_riddle` accepts the rotating code, scopes a volunteer to their station, audits
  `riddle.paused`, and returns `{error: ...}` for passcode failures so the rate limit commits. The
  `staff_passcodes` table is RLS-denied; `events.staff_passcode_epoch` invalidates codes on force
  rotate. The response also carries `event_id` and `event_name`. The demo seed sets the four
  `staff_passcode_*` game_config keys (300/6/30/10) as test placeholders.
- `rpc_purchase` and `rpc_use_item` are live; `items` has shield/radar/hint and `item_uses` is the
  idempotent consumption log. The demo seed sets shield 40, radar 30, hint 20, task energy 50, and
  100 starting energy as test placeholders. `rpc_redeem_claim` awards the task energy and
  `rpc_admin_void_award` reverses it.
- `rpc_use_imposter`, `rpc_admin_inject_sabotage`, and `rpc_admin_cancel_sabotage` are live. The
  zone block is a `zone_blackouts` row; the shield and the imposter are exempt from the scoring
  guard; the snapshot team carries `sabotage`. The demo config uses a 20-minute unlock, 600-second
  block, and 3-zone maximum as placeholders.
- `rpc_use_imposter('reactor')`, `rpc_confirm_meltdown_fix`, `rpc_resolve_meltdown`, and the
  meltdown tick/cron are live. The meltdown locks the row, validates fresh site proximity, pays
  the two distinct non-imposter clearers, penalises every non-causing team on failure, and fans
  out to the public and every team topic.
- `rpc_admin_set_phase`, `rpc_admin_correct_points`, `rpc_admin_grant_imposter`,
  `rpc_admin_void_award`, `rpc_admin_inject_sabotage`, and `rpc_admin_cancel_sabotage` are live. All
  require an active admin staff row, write `audit_log`, and append to `broadcast_outbox`; phase
  changes publish to the public and every team topic.
- `rpc_admin_events`, `rpc_admin_teams`, `rpc_admin_checkins`, `rpc_admin_standings`, and
  `rpc_admin_audit` are live for the admin console. They are admin-guarded read-only calls and are
  not audited (they are polls).
- Sessions and claims are covered by `003_sessions.sql` (29 assertions); `004_time.sql` covers the
  clock, `005_realtime.sql` covers the outbox trigger, `006_admin.sql` covers the admin RPCs
  (14 assertions), `007_grid.sql` covers the hex grid (3 assertions), `008_phases.sql` covers
  the scheduled phases (6 assertions), `009_admin_reads.sql` covers the admin reads
  (6 assertions), `010_gate.sql` covers the gate pass (4 assertions), `011_staff.sql` covers
  the staff profile and station invariant (14 assertions), `012_staff_passcode.sql` covers the
  rotating code, station scope, grace, rate limit, and force rotation (26 assertions),
  `013_shop.sql` covers purchases, limits, idempotent uses, hints, and the energy award (31
  assertions), `014_sabotage.sql` covers the zone block, scoring exemption, admin inject/cancel,
  and the snapshot status (33 assertions), and `015_meltdown.sql` covers the reactor, sites,
  proximity, payouts/penalty, tick, cancellation, and snapshot (41 assertions). The snapshot still
  hides task coordinates until arrival.
- `admin@taskops.com` has `app_metadata.role = admin` and a `staff` row.
- The `admin-teams` Edge Function is at version 3 (create team, reset password).
- Docker is running. The local stack is migrated through all 33 migrations and `supabase test db`
  passes 317 assertions in 20 files. The Supabase CLI must be 3.5.0 (the CI pin); the older 2.x CLI
  cannot parse `[local_smtp]`. The remote has 32 migrations; the hex-grid migration is local until
  this branch is applied.
- TDD applies to the app; database tests are regression tests written with the migration.
- `split.md` is the temporary parallel-work agreement. Gate 0 is not signed; `docs/B_HANDOFF.md`
  lists what B can start (map markers, meltdown, radar, staff deploy) and what is still blocked
  (lootbox/gate work, admin staff management, product values). Dev B's staff auth/profile/routes,
  map viewport and the demo hex zone grid, volunteer claim flow, and admin phase/passcode core are
  in place; the admin live map and staff/station management remain.
- GitHub Actions recovered on 2026-12-03. The player, staff, and db workflows are green on `main`
  through the 1A.12 merge; the player workflow keeps `workflow_dispatch`. The outage-era PRs
  (#19–#28) were locally verified.

## Decisions and notes

- Player application id is `app.xynix.taskops`; the Kotlin package path moved to
  `app/xynix/taskops`. The volunteer surface is a web app, not Android.
- Riddle count is **12–15** (may change); staffing is 3× that. Run length is **3–4 hours**;
  heat structure is still open. The demo seed uses 3 placeholder riddles and has no end time.
- **Team identity:** the admin registers each team with its name and password. The app resolves the
  name through `rpc_team_login_name` to a synthetic email, signs in with `signInWithPassword`, then
  reads the header with `rpc_team_me`. Anonymous auth and join codes are no longer used. One device
  per team is enforced at distribution, not by the app.
- Account creation and password reset run through the `admin-teams` Edge Function, which verifies
  the admin JWT before using `service_role`.
- The Supabase MCP exposes projects, SQL, migrations, Edge Functions, logs, and keys, but **no auth
  configuration**. Email/password auth is configured and anonymous auth is not used; future auth
  policy changes remain dashboard steps.
- The Oracle schema review found no blocking DDL errors. Applied fixes: single-use imposter index,
  meltdown site/meltdown composite FK, radar expiry handling note, claim void/redeem exclusion,
  one check-in per session, interval close-pair check, event time order, `max_awards` dropped,
  `game_config_history` added.
- `rpc_event_snapshot.seq` is `broadcast_outbox.id`; positions always resync in full.
- Every new table enables RLS in its own migration.

## Blocked or waiting

- **Mapbox:** PR #42 is merged. The tile/zone/puck check is done on the emulator; the two-client
  blackout check remains.
- **B screen designs:** P-05 is B-owned; P-17 is A's zone picker on B's map. P-11, P-12, P-14,
  P-18, P-19, P-23 are still requirements. Design ownership is shared: B designs them with A's
  input, no formal approval gate.
- **Product values:** lootbox weights/radius, radar identity, zone-block duration, meltdown
  split/scope/sites, item costs, task energy, and shield duration (`PRD.md` §8).
- **A RPCs:** none remaining. The shop, sabotage, meltdown, gate, admin read, staff passcode, and
  hardening RPCs are done.
- **Real event content:** the final campus zone list, station locations, and the 12-15 riddles;
  the demo placeholders are live.
- **Staff migrations:** `20261203090000_a_staff_station_required` and
  `20261203091000_b_staff_profile` are applied to the remote (2026-12-03).
- **B follow-ups:** the volunteer claim flow is verified; the remaining map modes (meltdown map
  and site scan, radar overlay), lootboxes, gates, admin live map, admin staff/station management,
  and the staff web deploy are not implemented. `staff.yml` and `db.yml` are in place.
- **GitHub Actions:** recovered; the workflows are green on `main`.

## Next step

- A: hardening, 5.6, and 5.8 are done; `0027_a_hardening` and `0028_a_archive` are on the remote.
  The map tile/zone check is done; the next release tag waits on the two-client blackout check and
  the §8 radar decision.
- B: run the two-client blackout check, then build the meltdown map/site scan, radar overlay,
  lootboxes, gates, admin live map, and staff/station management; deploy the staff web.
- A+B: decide the §8 values and the real campus/zones/riddles.
- `v0.0.3-alpha` is on the internal track and submitted to closed testing review; `v0.0.4-alpha`
  follows the two-client blackout check.

## Decisions locked (do not reopen without a product change)

- Split: Dev A owns `supabase/` core objects and RPCs plus the player shell, riddle, session,
  scoring, sabotage, leaderboard, shop; Dev B owns map, lootbox, radar, gates, AR, and `app_staff`.
- Both developers may write migrations, under the rules in `split.md` §2.2.
- The demo uses a uniform hex grid (100 m edge placeholder) over the VIT campus bbox; the final
  cell size, play area, and approach buffers are open.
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
  at any station. Codes rotate every five minutes; grace, format, and the attempt limit are open.
  A visible personal code is traceable but still shareable, so teams can pause themselves if they
  see it; rotation and rate limiting are mitigations, not a hard guarantee.
- One station per volunteer; a station can have several volunteers. The admin creates, assigns, and
  deactivates volunteers through `admin-staff`; the typed claim-code fallback is retained.
- One riddle may be active per team; any number may be paused.
- A dismissed finish QR voids its claim; the volunteer cannot score without a QR.
- Anti-spoofing and anti-camping mechanics are not modelled.
- Cost must remain $0.

## Open items

All undecided product values live in `PRD.md` §8. Demo/test placeholders are labelled and do not
decide them.

## Admin console slice (2026-12-05)

- **Teams:** `AdminTeamsScreen` / `AdminTeamsRepository` wrap `rpc_admin_teams` and the `admin-teams` Edge Function. Registration and reset show the password once; duplicate/auth/password failures map to operator-facing messages. No DB change; `admin-teams` now also requires an active admin `staff` row (not just `app_metadata`) while keeping its actions unchanged.
- **Stations/staff:** `20261205170000_b_admin_console.sql` adds admin-only `rpc_admin_stations`, `rpc_admin_create_station`, `rpc_admin_update_station`, `rpc_admin_staff`, `rpc_admin_assign_station`, `rpc_admin_set_staff_active`, `rpc_admin_zones`, and `rpc_admin_sabotages` (security definer, `search_path = ''`, auth revoked from public/anon). Station create/update and assignment/activation audit without passwords. Assignment and deactivation clear `staff_passcodes`; the last active admin cannot be deactivated. `admin-staff` requires an active admin `staff` row, validates event/station, compensates the auth user on insert failure, and supports create, reset, and bulk create.
- **UI:** Stations and Volunteers tabs, create/edit station, create volunteer with one-time generated credentials, reset, assign, and activate/deactivate with confirm. The live map is a no-package `CustomPaint` bbox canvas with dots, labels, last-seen age, refresh, and empty/error states. Sabotage grants the imposter prerequisite, selects 1-3 zones, injects/cancels with a reason, and force-resolves the meltdown. Audit exports ranked CSV with RFC 4180 escaping, copy, and web download.
- **Routes:** teams, volunteers, stations, live map, sabotage, corrections, and audit tiles are live
  in `admin_home_screen.dart`/`staff_app.dart`.
- **Verification:** `flutter analyze` clean; `flutter test` **85** passing; `dart format --set-exit-if-changed` clean; `deno check --node-modules-dir=auto` clean for `admin-staff` and `admin-teams`. `supabase/tests/022_admin_console.sql` (**50** assertions) passes in the combined suite: **458** assertions in 23 files with the lootbox migration. The admin UI has not been deployed to Pages or tested against the remote Edge Function yet.

## Admin console follow-up (2026-12-06)

- **Corrections:** `AdminCorrectionsScreen` / `AdminCorrectionsRepository` read `rpc_admin_teams`
  and `rpc_admin_checkins`, apply `rpc_admin_correct_points` and `rpc_admin_correct_energy`, and
  void an award with `rpc_admin_void_award`. A correction requires a non-zero signed delta and a
  reason for both points and energy; voided rows stay visible with a Voided chip and no Void action.
  The tile and `/admin/corrections` route are live. Errors (`reason_required`, `invalid_delta`,
  `points_below_zero`, `energy_below_zero`, `*_not_found`, `not_admin`) map to operator copy. Tests
  use a fake corrections client.
- **Energy correction:** `20261207090000_a_admin_energy_correction` adds
  `rpc_admin_correct_energy`; it writes `energy_ledger` with reason `admin_correction`, audits
  `admin.correct_energy`, broadcasts `energy.changed`, and rejects zero, reasonless, and below-zero
  corrections. The corrections screen adds a second card with its own delta/reason and shares the
  selected team.
- **Meltdown site QR print:** `AdminMeltdownSite.qrCode` parses `qr_code` from `rpc_admin_meltdown`.
  The sabotage meltdown card shows both site QRs and a Print action; `printQrSheet` renders each
  code with `QrPainter.toImageData`, writes an A4 print page into a new browser tab, and calls
  `window.print()`. Non-web builds report that printing needs the web app. The P-19 site scan
  remains.
- **Admin live map:** `app_staff` now depends on `mapbox_maps_flutter` 3.36.1 (web) and `web`.
  `AdminMapboxSurface` creates the source/layers after style load, locks the camera to the campus
  bounds with the night preset, and draws coloured team dots, an imposter halo, and name/last-seen
  labels from `rpc_admin_positions`. Without a public `MAPBOX_ACCESS_TOKEN` the screen keeps the
  `CustomPaint` canvas and shows a token hint. `AdminMapScreen.surfaceBuilder` is the widget-test
  seam; the real surface was checked in headless Chromium against the campus basemap.
- **Fix:** new stations default to the campus center (12.842882, 80.154544) instead of the old
  Bangalore placeholder; an admin can still overwrite both coordinates.
- **Verification:** `flutter analyze` reports only Flutter deprecation infos; `flutter test` **92**
  passing; `dart format --set-exit-if-changed` clean; `flutter build web -t lib/main_admin.dart
  --dart-define-from-file=../dart_defines.json` succeeds. The staff web deploy remains.

## Imposter admin (2026-12-06)

- **Revoke RPC:** `20261206140000_a_admin_imposter_revoke` adds
  `rpc_admin_revoke_imposter(p_team_id, p_reason)`. It is admin-guarded, locks the team row,
  returns `changed: false` when the team is already not an imposter, and raises `sabotage_active`
  while that team has an active sabotage. It audits `admin.revoke_imposter` and broadcasts
  `{kind: imposter, is_imposter: false}` on the team topic. The grant RPC is unchanged.
- **UI:** the sabotage screen now enables Grant only when the selected team is not an imposter and
  adds Remove imposter, which asks for a reason. The active-sabotage guard maps to “That team has an
  active sabotage. Cancel it first.”
- **Cancel resets the role:** `20261206141000_a_admin_cancel_clears_imposter` redefines
  `rpc_admin_cancel_sabotage` so both the zone-lockout and reactor branches set
  `teams.is_imposter = false`; `rpc_resolve_meltdown` already cleared it for force-resolve/fail.
  After a cancel the admin must grant the power again. The revoke RPC's active-sabotage guard still
  tells the admin to cancel first, which now also consumes the power.
- **Role lifecycle (verified):** the imposter flag is not cleared by starting a sabotage. It stays
  true while the zone block or meltdown is active, then the zone-block tick, the meltdown
  resolve/fail path, or an admin cancel clears it. New assertions pin the “stays true after start”
  half (`014`/`015`), the cancel reset (`014`/`015`/`022`), and the force-resolve reset (`016`).
- **Verification:** app `flutter test` **103** passing, including the remove/grant/guard and
  energy-correction cases. `014_sabotage` (40), `015_meltdown` (46), `016_hardening` (14), and
  `022_admin_console` (66) pass locally through `psql` against the running Supabase Postgres
  container; `022` applied the missing migrations in a rolled-back transaction because the local
  Supabase CLI is not installed. The admin migrations are applied to the remote (2026-12-06).
- **Remote history (2026-12-06):** the remote had branch-applied timestamps for the same migrations
  (`a_hex_zones`, `a_exit_riddle`, `b_lootboxes`, `b_admin_console`, `a_zone_fog`,
  `a_zone_visit_backfill`); the history was repaired to the local versions without re-running SQL.
  A transient `20261206150326_a_imposter_clear_cancel` was superseded by `20261206141000` because it
  dropped the PI-33 exact-window blackout delete; do not re-push it.
