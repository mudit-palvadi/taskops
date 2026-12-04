# Dev B handoff — Gate 0 and Phase 1 status

Temporary working note, like `split.md`. Delete once Gate 0 is signed off. Last updated
**2026-12-04** in PR #37: volunteer claim scoring and the admin phase/passcode core are
implemented; map PR #32 is merged with the manual token/device check still pending.

## Ready now

- **Map foundation:** `mapbox_maps_flutter` 3.36.1 is merged on `main` (PR #32); the map
  screen/cubit render zones, self/accuracy, arrived pins, flags, lootbox markers, blackouts, and the
  zone picker. The public token is supplied as `MAPBOX_ACCESS_TOKEN`; an empty token shows
  the placeholder. Realtime invalidation covers the public topic too, so blackouts and phase changes
  reach every client.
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
  captured at use time. B's radar overlay can use that payload; a `rpc_radar_scan` wrapper is
  optional. Shield is one purchase per team. The shop now has **Use** for an owned shield or radar:
  the shield shows its active expiry and the radar shows the captured team list for 30 s.
- **Imposter/sabotage:** `rpc_use_imposter` black-outs 1–3 zones; `rpc_admin_inject_sabotage` and
  `rpc_admin_cancel_sabotage` are live. The snapshot team has `sabotage`, the map has the
  `blackouts` rows, and `rpc_redeem_claim` refuses `zone_blocked` unless the team is the imposter
  or shielded. The P-16 UI is A's; B's map shows the block. The inject/cancel RPCs are live; their
  admin UI is still 2B.5.
- **Meltdown:** `rpc_use_imposter('reactor')`, `rpc_confirm_meltdown_fix`, and
  `rpc_resolve_meltdown` are live; the snapshot `meltdown` has the state, expiry, penalty, and the
  two site lat/lng/state rows. The tick and site/resolved/failed broadcasts go to every team topic.
  B owns the P-18 map and P-19 site QR; the force-resolve RPC is live but its admin UI is still
  pending. Site QRs are in `meltdown_sites.qr_code`; `rpc_admin_meltdown(event_id)` now returns the
  latest meltdown and both site QR codes to an admin, so P-19 can print them (PI-27 server side).
- **Admin map reads:** `rpc_admin_positions(event_id, updated_since)` returns the latest team
  positions (name, colour, imposter flag, lat/lng, accuracy, heading, speed, updated_at) for the
  admin live map; `rpc_admin_meltdown(event_id)` returns the latest meltdown with its two site QR
  codes and state. Both are admin-only and pull-based.

- **Shared position:** `app_player/lib/core/position/location_service.dart` provides
  `LocationService.fixes`, `latest`, `start()`, `stop()`, `dispose()`. It is app-scoped and starts
  after the location permission is granted. Read it from the map route; do not start a separate
  GPS stream.
- **Typed snapshot:** `GameSnapshot` now exposes `zones[].geom`, `blackouts`, `meltdown`,
  `lootboxes`, `shop`, and `TeamHeader.shieldUntil`. `GameSnapshot.raw` keeps the full server JSON
  as a fallback.
- **Map route:** `/map` renders the map; the optional `mode=zone_pick` query reads `max` from
  `GoRouterState` and returns sorted ids. The reusable `ZoneSheet` is in
  `app_player/lib/features/home/zone_sheet.dart`.
- **Volunteer web:** the volunteer home shows the rotating passcode and station; scan (browser
  camera, `mobile_scanner`) or typed claim code opens the claim, shows team/task/elapsed, takes
  quality plus 0–100 volunteer points, and returns the server-computed award. `rpc_claim_lookup`
  accepts the short code or the scanned claim id; `rpc_redeem_claim` is live and tested. Browser
  scanning needs HTTPS; Chrome/Edge/Safari use the native detector, Firefox falls back to a CDN
  WASM backend, and typed entry is the no-camera fallback (it still needs a connection). The `admin-teams` Edge
  Function is at v3 (create team, reset password).
- **Gate pass:** `rpc_gate_passed(task_id, elapsed_s)` is live; the gate mini-games can record
  their result and `rpc_open_riddle` will accept the task.
- **Admin mutating calls:** payloads for `rpc_admin_set_phase`, `rpc_admin_correct_points`,
  `rpc_admin_grant_imposter`, `rpc_admin_void_award`, `rpc_admin_inject_sabotage`, and
  `rpc_admin_cancel_sabotage` are live; the core payloads are documented in `split.md` §4.8. The
  phase and claim screens are live; corrections, sabotage, and audit remain placeholders.
- **Admin reads:** `rpc_admin_events`, `rpc_admin_teams`, `rpc_admin_checkins`,
  `rpc_admin_standings`, and `rpc_admin_audit` are live; use them for the console lists.
- **Demo fixture:** `docs/DEMO_EVENT.md` has a live remote event, 12 zones, 3 tasks, Demo Team
  (`TaskOpsDemo2026!`), a demo volunteer (`TaskOpsVol2026!`), and a per-volunteer rotating code.

## Still blocking

| Blocker | Owner | Notes |
| --- | --- | --- |
| Mapbox token | B | The map is merged; set `MAPBOX_ACCESS_TOKEN` locally/Codemagic and do the manual tile/device check. |
| B screen designs | A + B | P-05, P-11, P-12, P-14, P-18, P-19, P-23 are requirements. Design ownership is shared: B designs them with A's input, no formal approval gate. |
| Meltdown surfaces | B | Server and the admin QR read are live; B's P-18 map and P-19 print UI remain. |
| Product values | A + B | Lootbox weights/radius, radar duration/identity, zone-block duration, meltdown split/scope/sites, item costs, and staff passcode format/grace/attempt limit. See `PRD.md` §8. |
| Admin live map | B | `rpc_admin_positions` is live; B's admin map UI remains. |
| Staff/station management | B | `admin-staff` and station RPCs are not implemented; 1B.6 cannot start. |
| B CI/deploy | B | CI is in place; the staff web deploy to Cloudflare Pages is not documented yet. |

## Safe starting order

1. Volunteer claim scoring (1B.4): implemented in PR #37; run the phone-browser scan and
   typed code checks against the demo event.
2. Admin phase/passcode/claim core (1B.5): implemented in PR #37; the live map still
   needs `rpc_admin_positions`, and staff/station management still needs `admin-staff`.
3. Map (1B.1/1B.2): the foundation is merged on `main`; the snapshot now carries the meltdown
   object, so 1B.3 is unblocked. Set `MAPBOX_ACCESS_TOKEN` and do the manual tile/device
   and two-client blackout check. The zone picker is `/map?mode=zone_pick&max=3`; A's P-16 uses it
   with a fallback list. B designs the remaining map screens with A's input.
4. Gates/lootboxes/radar/meltdown sites: gate integration and the shop RPCs are ready
   (`rpc_gate_passed`, `rpc_purchase`, `rpc_use_item`); lootboxes/radar still wait for the
   reward/radar values. The radar scan should call `rpc_use_item('radar', null, key)` before
   revealing. The P-19 site scan calls `rpc_confirm_meltdown_fix`.

## Coordination

- Push a `b/*` branch; rebase on `main` before review.
- Log every contract change in `split.md` §10. Shared docs (`PRD`, `ARCHITECTURE`, `split.md`)
  change by agreement; `Phases`/`Memory` are append-only.
- The local audit is against `main`; keep this handoff current.
