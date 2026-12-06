# Dev B handoff — Gate 0 and Phase 1 status

Temporary working note, like `split.md`. Delete once Gate 0 is signed off. Last updated
**2026-12-06**: the admin corrections screen, meltdown site-QR print, and the Mapbox web live map
are in, and station creation defaults to the campus center. PR #42 merged the VIT map viewport and
score loop, PR #43 added the any-volunteer lost-team exit, PR #44 added the campus hex grid, night
style, and radar overlay, PR #45 added the lootbox loop, and PR #46 added the admin console (teams,
staff/stations, live map, sabotage, audit/export). The demo grid is **102 zones at 80 m**, with
**34–51 random lootboxes** (one per 2–3 zones); sabotage zone picking is map-only and rotating
blackouts are live. The P-12 gate
mini-games are implemented; the volunteer demo remains ungated. The manual tile and typed-claim
checks are done; the two-client blackout and phone-browser camera checks remain.

## Ready now

- **Map:** PR #42 merged `mapbox_maps_flutter` 3.36.1 with a camera fixed to VIT Chennai, panning
  bounded to the campus outline, and a dark mask over the area outside it. PR #44 adds the Mapbox
  `night` preset, the **102-zone** campus hex grid at **80 m** edge with `Z01…` labels, and the radar overlay. Zones are
  fogged until `zone_visits` marks them explored (cloudy fill, no label, no riddle hint); normal zone
  taps are no-ops, while the zone picker still selects. A completed task does not fill its zone; it
  places a flag at the exact completion point. The own-position marker is bright amber with a white
  halo and dark stroke for night visibility. The map renders self/accuracy, arrived pins, flags,
  lootbox markers, blackouts, radar teams, and the zone picker. The public token is supplied as
  `MAPBOX_ACCESS_TOKEN`; an empty token shows the placeholder. Realtime invalidation covers the
  public topic too, so blackouts and phase changes reach every client. Tiles/zones/puck are checked
  on the emulator; the two-client blackout check remains.
- **Staff auth:** email/password sign-in, `/volunteer` and `/admin` routes with role guards,
  `rpc_staff_me` profile/station loading, and the volunteer station invariant. `staff.yml` and
  `db.yml` are in `.github/workflows`.
- **Staff passcode:** `rpc_staff_passcode` returns the caller's rotating code plus the event
  id/name; the admin can force a rotation with `rpc_admin_rotate_passcode`. `rpc_unlock_riddle`
  accepts the code, scopes a volunteer to their station, audits the pause, and rate-limits
  attempts. The volunteer/admin cards show a server-synced countdown, clear to “Passcode
  unavailable” on failure, refresh at expiry/resume, and offer admin force-rotate with a
  confirmation.
- **Shop/energy:** `rpc_purchase` and `rpc_use_item` are live; the snapshot shop includes
  `purchase_limit`, and the task award adds energy. The demo team starts with test energy. Radar is
  one purchase per team and 30 seconds active: `rpc_use_item('radar', null, key)` inserts one active
  `radar_scans` row and returns `{ effect: 'radar', expires_at, teams: [...] }` with the positions
  captured at use time. The player map now opens from the shop's radar use with those captured
  positions, draws a team marker/name for 30 seconds, and clears them at the server expiry; no
  `rpc_radar_scan` wrapper is needed. Shield is one purchase per team. The shop has **Use** for an
  owned shield or radar: the shield shows its active expiry; the radar opens the map.
- **Imposter/sabotage:** `rpc_use_imposter` black-outs 1–3 zones; `rpc_admin_inject_sabotage` and
  `rpc_admin_cancel_sabotage` are live. The snapshot team has `sabotage`, the map has the
  `blackouts` rows, and `rpc_redeem_claim` refuses `zone_blocked` unless the team is the imposter
  or shielded. The P-16 UI is A's; B's map shows the block. The inject/cancel RPCs and their admin
  UI are live.
- **Meltdown:** `rpc_use_imposter('reactor')`, `rpc_confirm_meltdown_fix`, and
  `rpc_resolve_meltdown` are live; the snapshot `meltdown` has the state, expiry, penalty, and the
  two site lat/lng/state rows. The tick and site/resolved/failed broadcasts go to every team topic.
  P-18 is now in the player: an active meltdown raises a red alert over any screen, opens the map
  in meltdown mode, detaches the normal layers, and shows the two sites with a countdown and current
  penalty. P-19 has the manual fallback: tapping a site shows its distance/state and accepts the
  code printed under the site QR. Camera scanning of the printed QR is still pending. Site QRs are
  in `meltdown_sites.qr_code`; `rpc_admin_meltdown(event_id)` returns both site QR codes to an admin,
  and the admin sabotage screen prints them; the camera scan surface can follow.
- **Admin map reads:** `rpc_admin_positions(event_id, updated_since)` returns the latest team
  positions (name, colour, imposter flag, lat/lng, accuracy, heading, speed, updated_at) for the
  admin live map; `rpc_admin_meltdown(event_id)` returns the latest meltdown with its two site QR
  codes and state. Both are admin-only and pull-based.

- **Shared position:** `app_player/lib/core/position/location_service.dart` provides
  `LocationService.fixes`, `latest`, `start()`, `stop()`, `dispose()`. It is app-scoped and starts
  after the location permission is granted. Read it from the map route; do not start a separate
  GPS stream. The tracker flushes a pending batch every 2 seconds; `rpc_report_positions` records
  every zone crossed in the batch and returns `visited_zone_ids`, so the map can refresh fog without
  waiting for a full batch or a manual reload.
- **Typed snapshot:** `GameSnapshot` now exposes `zones[].geom`, `blackouts`, `meltdown`,
  `lootboxes`, `shop`, and `TeamHeader.shieldUntil`. `GameSnapshot.raw` keeps the full server JSON
  as a fallback.
- **Map route:** `/map` renders the map; the optional `mode=zone_pick` query reads `max` from
  `GoRouterState` and returns sorted ids. The reusable `ZoneSheet` is in
  `app_player/lib/features/home/zone_sheet.dart`.
- **Volunteer web:** verified end to end with typed claim entry: the volunteer home shows the
  rotating passcode and station; the claim lookup shows team/task/elapsed, takes quality plus
  0–100 volunteer points, and returns the server-computed award. The player QR now closes itself
  when the snapshot shows the task completed. `rpc_claim_lookup` accepts the short code or the
  scanned claim id; `rpc_redeem_claim` is live and tested. Browser camera scanning needs HTTPS;
  Chrome/Edge/Safari use the native detector, Firefox falls back to a CDN WASM backend, and typed
  entry is the no-camera fallback. The `admin-teams` Edge Function is at v3 (create team, reset
  password). The phone-browser camera scan waits on the staff web HTTPS deploy.
- **Gate pass:** `rpc_gate_passed(task_id, elapsed_s)` is live; the gate mini-games can record
  their result and `rpc_open_riddle` will accept the task.
- **Lootboxes:** `20261205160000_b_lootboxes` adds `lootboxes.gate_id`, a per-team claim
  `idempotency_key` with a partial unique index, and `lootbox_gate_passes`. `spawn_lootboxes(event_id)`
  reads `game_config.lootbox_spawns`, snaps each point to the nearest zone, skips an existing box
  within 1 m (so a repeated seed is a no-op), and returns `{spawned, lootbox_ids}`; the revoked-from-
  public function is wrapped by audited `rpc_admin_spawn_lootboxes`. `rpc_lootbox_gate_passed` mirrors
  `rpc_gate_passed` with proximity and a gate-not-required guard. `rpc_open_lootbox` locks the box,
  replays by `(team, idempotency_key)`, checks phase/radius/gate, rolls the `drop_table` array or
  `lootbox_drop_tables -> tier` (default fallback), filters the imposter reward before
  `starts_at + imposter_unlock_minute` or for an existing imposter, doubles energy in rush, writes the
  ledgers/cached totals, and broadcasts `lootbox.opened`/`lootbox.looted`. The snapshot lootbox rows
  now carry tier, distance, radius, in-range, gate, holder, and claim time. The player has the P-11
  sheet (too far, gate, holder, spinner, reveal, inline retries) and map taps query both lootbox
  layers before zones, with an in-range banner and a refresh after the sheet. The demo seed spawns
  **one box per hex** (currently **102**) with placeholder 40 m radius/weights; one demo lootbox is
  gated.
- **Admin mutating calls:** payloads for `rpc_admin_set_phase`, `rpc_admin_correct_points`,
  `rpc_admin_grant_imposter`, `rpc_admin_void_award`, `rpc_admin_inject_sabotage`, and
  `rpc_admin_cancel_sabotage` are live; the core payloads are documented in `split.md` §4.8. The
  phase and claim screens are live; teams, staff/stations, sabotage, live map, audit, and corrections
  are merged in PR #46 plus the 2026-12-06 follow-up.
- **Admin reads:** `rpc_admin_events`, `rpc_admin_teams`, `rpc_admin_checkins`,
  `rpc_admin_standings`, and `rpc_admin_audit` are live; use them for the console lists.
- **Admin corrections:** `AdminCorrectionsScreen` reads `rpc_admin_checkins` and `rpc_admin_teams`,
  adjusts points through `rpc_admin_correct_points`, adjusts energy through
  `rpc_admin_correct_energy`, and voids an award through `rpc_admin_void_award` with a required
  reason. The tile is live at `/admin/corrections`; voided awards stay in the list with a Voided
  chip. The screen is tested with a fake client (8 cases).
- **Meltdown site QR print:** the sabotage screen now parses `meltdown_sites.qr_code` from
  `rpc_admin_meltdown`, shows both site QRs, and prints them as an A4 sheet through a generated
  browser window. Printing is web-only; the app test covers the dialog and the fallback message.
- **Admin live map:** `AdminMapboxSurface` mounts `mapbox_maps_flutter` 3.36.1 on web with the
  campus bounds, night preset, coloured team dots, and name/age labels. A public
  `MAPBOX_ACCESS_TOKEN` (`pk.`) is required; without it the old canvas and a token hint are shown.
  The rendering path was checked in headless Chromium against the campus basemap.
- **Imposter admin:** `rpc_admin_revoke_imposter(team_id, reason)` removes a mis-granted power and
  refuses while the team has an active sabotage (`sabotage_active`); the sabotage screen now has
  Grant/Remove buttons that follow the selected team's flag. The power clears normally when the zone
  block expires or the meltdown resolves/fails, and an admin cancel or force-resolve/fail now clears
  it too; after a cancel the power must be granted again.
- **Demo fixture:** `docs/DEMO_EVENT.md` has a live remote event, a campus hex zone grid, 2 tasks at
  the Tennis Court and Academic Block 3, Demo Team (`TaskOpsDemo2026!`), a demo volunteer
  (`TaskOpsVol2026!`), and a per-volunteer rotating code.

## Still blocking

| Blocker | Owner | Notes |
| --- | --- | --- |
| Map marker checks | B | Hex/night/radar/lootbox markers are live; the two-client blackout check remains. |
| Gates | B | P-12 code-debug, wire-routing, and terminal mini-games are implemented, with deterministic puzzles and gate-pass RPCs; the demo remains ungated. |
| Meltdown surfaces | B | P-18 alert/red map, the P-19 manual site-code sheet, and the admin site-QR print are live; the camera QR scan remains. |
| B screen designs | A + B | P-05, P-11, P-12, P-14, and P-18 are done; P-19 has the manual fallback plus admin print; the P-19 camera scan and P-23 AR remain. |
| Product values | A + B | Lootbox weights/radius, radar identity, zone-block duration, meltdown split/scope/sites, item costs, and staff passcode format/grace/attempt limit. See `PRD.md` §8. |
| B CI/deploy | B | Staff web is live at https://taskops-staff.pages.dev (Cloudflare Pages, project `taskops-staff`, direct upload); the P-19 phone camera scan over HTTPS remains. |

## Safe starting order

1. Map checks (1B.1/1B.2): PR #42 is merged and the tile/zone/puck check is done; PR #44 adds the
   70-zone hex grid, night style, and radar overlay. Run the two-client blackout check and verify
   flags/lootbox markers with demo data. The zone picker is `/map?mode=zone_pick&max=3`; A's P-16
   uses it with a fallback list.
2. Meltdown map/site scan (1B.3): P-18 is implemented in the player alert and red map; the P-19
   manual code entry calls `rpc_confirm_meltdown_fix`. Remaining: camera scanning of the printed site
   QR and the admin QR print/read UI.
3. Staff web deploy is done: https://taskops-staff.pages.dev serves one build for both roles over
   HTTPS. Admin and volunteer password sign-in, the live teams feed, sabotage zone list, and the
   rotating passcode were verified from a clean session. Remaining: the phone-browser camera scan
   (typed entry is already verified) and the admin live Mapbox map, which needs the public token at
   build time.
4. Lootboxes are done and the remote demo has 3 placeholder boxes; the gate engine remains. The P-19
   site scan calls `rpc_confirm_meltdown_fix` and the site-QR print is live. The admin console slice
   (teams, staff/stations, corrections, audit, Mapbox live map, sabotage) is merged in PR #46 plus
   the 2026-12-06 follow-up.

## Coordination

- Push a `b/*` branch; rebase on `main` before review.
- Log every contract change in `split.md` §10. Shared docs (`PRD`, `ARCHITECTURE`, `split.md`)
  change by agreement; `Phases`/`Memory` are append-only.
- The local audit is against `main`; keep this handoff current.

## Admin console slice (2026-12-05, b/admin-console)

- **Teams (1B.7):** `AdminTeamsScreen` lists `rpc_admin_teams` with points, energy, and the imposter flag; create and reset call the `admin-teams` Edge Function through `AdminTeamsRepository`. The new password is shown once with a copy action; tests use a fake teams client. `admin-teams` now requires an active admin `staff` row in addition to a valid auth token, while its actions stay unchanged.
- **Staff/stations (1B.6):** `AdminStaffScreen` has Stations and Volunteers tabs. `0034_b_admin_console` adds admin-only `rpc_admin_stations`, `rpc_admin_create_station`, `rpc_admin_update_station`, `rpc_admin_staff`, `rpc_admin_assign_station`, `rpc_admin_set_staff_active`, `rpc_admin_zones`, and `rpc_admin_sabotages`. `admin-staff` creates/resets volunteer auth users only after an active admin staff row check; station assignment and activation stay RPC-based.
- **Audit/export (2B.6):** `AdminAuditScreen` reads `rpc_admin_audit` and `rpc_admin_standings`, ranks the CSV locally, and supports copy plus a web download.
- **Live map (1B.5):** `AdminMapScreen` reads events, teams, and `rpc_admin_positions`; the 2026-12-06 follow-up replaces the canvas with a Mapbox web surface.
- **Sabotage (2B.5):** `AdminSabotageScreen` grants the imposter prerequisite, selects 1-3 zones, injects/cancels with a reason, and force-resolves or fails an active meltdown; the follow-up adds site-QR print.
- **Verification:** `flutter analyze` clean (only Flutter deprecation infos), `flutter test` **103** passing, `dart format --set-exit-if-changed` clean, `deno check --node-modules-dir=auto` clean for `admin-staff` and `admin-teams`. `022_admin_console.sql` (**66** assertions), `014_sabotage` (40), `015_meltdown` (46), and `016_hardening` (14) pass locally through `psql`; the full `supabase test db` suite runs in CI.

## Admin console follow-up (2026-12-06)

- **Corrections:** `AdminCorrectionsScreen` / `AdminCorrectionsRepository` over `rpc_admin_checkins`, `rpc_admin_teams`, `rpc_admin_correct_points`, `rpc_admin_correct_energy`, and `rpc_admin_void_award`; `/admin/corrections` and the home tile are live. The screen validates a non-zero delta and a reason for both points and energy, shows the current totals, disables Void on voided check-ins, and maps `points_below_zero` / `energy_below_zero` / `required` / `not_found` errors to operator copy.
- **Imposter revoke:** `20261206140000_a_admin_imposter_revoke` adds `rpc_admin_revoke_imposter(team_id, reason)`; it is idempotent, audited as `admin.revoke_imposter`, broadcasts on the team topic, and returns `sabotage_active` while an active sabotage exists. `20261206141000_a_admin_cancel_clears_imposter` makes `rpc_admin_cancel_sabotage` clear the flag for both zone lockouts and reactors; `rpc_resolve_meltdown` already cleared it. The sabotage screen's Grant button is disabled for an imposter and a Remove button asks for a reason. `022_admin_console` covers revoke/regrant/guard/audit and the cancel reset; `014`/`015` assert the marker survives the start of a sabotage and clears on cancel; `016` covers force-resolve.
- **Meltdown print (P-19 print half):** `AdminMeltdownSite.qrCode` parses `qr_code`; the sabotage meltdown card opens a site-QR dialog. `printQrSheet` renders each code with `QrPainter.toImageData`, writes a print-styled A4 page into a new tab, and calls `window.print()`; non-web builds throw an unsupported message. The P-19 site scan remains.
- **Admin live map:** added `mapbox_maps_flutter` 3.36.1 and `web` to `app_staff`, with `AdminMapboxSurface` (source/layers created after style load, campus camera lock, imposter halo, name + last-seen labels). `AdminMapScreen.surfaceBuilder` is the test seam. Verified rendering in headless Chromium against the campus basemap.
- **Fixes:** station creation now defaults to the campus center instead of the old Bangalore placeholder; an admin can still overwrite both coordinates.
- **Verification:** web build with `--dart-define-from-file=../dart_defines.json` succeeds; `flutter test` 103; the DB files above pass locally. The remaining external steps are applying the energy migration to the remote and the Cloudflare Pages deploy.

## Player map, imposter picker, and shield scope (2026-12-06)

- **No zone numbers for teams:** the Mapbox zone symbol layer is removed, the home section is
  "Riddles here", the zone sheet is "This area", the riddle header drops its `Zone Z##` chip, and
  the blackout card shows a zone count. The imposter reviews a count ("2 zones selected") instead of
  numbered chips; selection is still map-only, with a Clear action and a "Change zones on map"
  button.
- **Picker layout:** the bottom bar is now a full-width count above two buttons inside `SafeArea`,
  so narrow phones no longer wrap the count one character per line or clip Confirm.
- **Selected zones:** an opaque dark-grey fill (`#374151`) under the existing white selection edge.
- **Shielded meltdowns:** `20261206173000_a_reactor_shield_scope.sql` adds `meltdowns.spared_team_ids`
  and `teams.shield_used_at`/`shield_used_sabotage_id`. A trigger spends active shields at reactor
  start, records the spared teams, and a fix guard refuses `meltdown_shielded`. The failure penalty
  and payout pot skip spared teams; the imposter is hidden from the meltdown snapshot too. The
  snapshot wrapper attaches `team.shield_used` for the active sabotage, and the home shows a
  shield-used alert.
- **Verification:** player **231** tests, analyze/format clean; DB suite **503** assertions with
  `015_meltdown` at **54**. The migration is applied to the remote demo project and a live
  `rpc_event_snapshot` call succeeds. Player **v0.0.14-alpha** (version code **1017**) is uploaded to
  the Play alpha track.

## Slot reset (2026-12-07)

- **DB:** `20261206190000_a_slot_reset.sql` adds `events.current_slot` and `event_slot_archives`
  (unique per event/slot). `rpc_admin_reset_slot(event, starts_at, starting_energy, confirm)` builds a
  slot archive, deletes sessions/claims/check-ins/ledgers/items/positions/visits/reveals/sabotage/
  blackouts, re-spawns lootboxes, resets teams, advances the slot, and returns the event to lobby. The
  previous duration is preserved. `rpc_admin_slot_archives`/`rpc_admin_slot_archive` expose the
  archives; `rpc_admin_events` now returns `current_slot`.
- **UI:** Event phase shows the current slot, a **Reset for next slot** dialog (next start date/time,
  starting energy, type-the-event-name confirmation), and a **Slot archives** dialog with JSON
  download.
- **Lootboxes:** `spawn_lootboxes` reads `lootbox_spawn_ratio` and places one box per 2–3 randomly
  selected zones (34–51 on the demo grid), every fifth rare; the fixed `lootbox_spawns` config is a
  fallback. Slot reset deletes and re-rolls the set.
- **Per-team reset:** `rpc_admin_reset_team(team, starting_energy, confirm)` clears one team's play
  rows/claims, releases its lootboxes, and resets its points/energy/flags; it refuses while that team
  has an active sabotage. Teams screen has a restart action per row.
- **Volunteers:** New volunteer takes display name, optional email, optional password (min 8; blank
  generates), and station. The Edge Function accepts `password`; the UI shows it once.
- **Audit:** `rpc_admin_audit` joins `staff` by the actor uid and returns `actor_name`/`actor_role`;
  the audit feed shows the volunteer name on `riddle.exited` rows.
- **Verification:** DB suite **576** assertions (`027` 26, `028` 7); staff **100** tests, analyze and
  format clean. Migrations applied to the remote demo; `admin-staff` deployed (v2); Pages redeployed.
  The remote demo now has **34** boxes (6 rare) across 34 zones; a slot reset re-rolls the set.

