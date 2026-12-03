# Dev B handoff — Gate 0 status

Temporary working note, like `split.md`. Delete once Gate 0 is signed off. Last updated
**2026-12-03** on `main` plus the staff passcode and map-interface changes.

## Ready now

- **Staff auth:** email/password sign-in, `/volunteer` and `/admin` routes with role guards,
  `rpc_staff_me` profile/station loading, and the volunteer station invariant. `staff.yml` and
  `db.yml` are in `.github/workflows`.
- **Staff passcode:** `rpc_staff_passcode` returns the caller's rotating code; the admin can force
  a rotation with `rpc_admin_rotate_passcode`. `rpc_unlock_riddle` accepts the code, scopes a
  volunteer to their station, audits the pause, and rate-limits attempts. The volunteer/admin
  screens can display the code and countdown now.
- **Shop/energy:** `rpc_purchase` and `rpc_use_item` are live; the snapshot shop includes
  `purchase_limit`, and the task award adds energy. The demo team starts with test energy. B's
  `rpc_radar_scan` should call `rpc_use_item('radar', null, key)` before revealing.
- **Imposter/sabotage:** `rpc_use_imposter` black-outs 1–3 zones; `rpc_admin_inject_sabotage` and
  `rpc_admin_cancel_sabotage` are live. The snapshot team has `sabotage`, the map has the
  `blackouts` rows, and `rpc_redeem_claim` refuses `zone_blocked` unless the team is the imposter
  or shielded. The P-16 UI is A's; B's map shows the block and the admin console can inject/cancel.
- **Meltdown:** `rpc_use_imposter('reactor')`, `rpc_confirm_meltdown_fix`, and
  `rpc_resolve_meltdown` are live; the snapshot `meltdown` has the state, expiry, penalty, and the
  two site lat/lng/state rows. The tick and site/resolved/failed broadcasts go to every team topic.
  B owns the P-18 map and P-19 site QR; the admin console can force-resolve. Site QRs are in
  `meltdown_sites.qr_code`; no read/print RPC exists yet (PI-27), so the demo reads them from the DB.

- **Shared position:** `app_player/lib/core/position/location_service.dart` provides
  `LocationService.fixes`, `latest`, `start()`, `stop()`, `dispose()`. It is app-scoped and starts
  after the location permission is granted. Read it from the map route; do not start a separate
  GPS stream.
- **Typed snapshot:** `GameSnapshot` now exposes `zones[].geom`, `blackouts`, `meltdown`,
  `lootboxes`, `shop`, and `TeamHeader.shieldUntil`. `GameSnapshot.raw` keeps the full server JSON
  as a fallback.
- **Map route:** `/map` exists with the optional `mode` query; read `max` from
  `GoRouterState`. The reusable `ZoneSheet` is in `app_player/lib/features/home/zone_sheet.dart`.
- **Volunteer web server side:** `rpc_claim_lookup` and `rpc_redeem_claim` are live and tested.
  The `admin-teams` Edge Function is at v3 (create team, reset password).
- **Gate pass:** `rpc_gate_passed(task_id, elapsed_s)` is live; the gate mini-games can record
  their result and `rpc_open_riddle` will accept the task.
- **Admin mutating calls:** payloads for `rpc_admin_set_phase`, `rpc_admin_correct_points`,
  `rpc_admin_grant_imposter`, and `rpc_admin_void_award` are documented in `split.md` §4.8.
- **Admin reads:** `rpc_admin_events`, `rpc_admin_teams`, `rpc_admin_checkins`,
  `rpc_admin_standings`, and `rpc_admin_audit` are live; use them for the console lists.
- **Demo fixture:** `docs/DEMO_EVENT.md` has a live remote event, 12 zones, 3 tasks, Demo Team
  (`TaskOpsDemo2026!`), a demo volunteer (`TaskOpsVol2026!`), and a per-volunteer rotating code.

## Still blocking

| Blocker | Owner | Notes |
| --- | --- | --- |
| Mapbox package + token | A + B | B provides the public token; A adds `mapbox_maps_flutter` to `app_player/pubspec.yaml` and the Codemagic/`--dart-define` wiring. B must not edit `pubspec.yaml`. |
| B screen designs | A + B | P-05, P-11, P-12, P-14, P-18, P-19, P-23 are requirements, not handed-over designs. Agree whether A hands them over or B designs and A approves. |
| Meltdown surfaces | B | The server is live; B's P-18 map and P-19 site QR remain. |
| Product values | A + B | Lootbox weights/radius, radar duration/identity, zone-block duration, meltdown split/scope/sites, item costs, and the staff passcode format/grace/attempt limit. See `PRD.md` §8. |
| B CI/deploy | B | CI is in place; the staff web deploy to Cloudflare Pages is not documented yet. |

## Safe starting order

1. Volunteer web (1B.4): claim lookup/redeem and the rotating passcode display are live; use the
   demo event.
2. Admin shell + phase control/live map (1B.5): phase/grant/correct/void, sabotage inject/cancel,
   and the read lists are available; own passcode view/force-rotate is live; `rpc_admin_positions`
   is B-owned.
3. Map (1B.1/1B.2): position, snapshot layers, the sabotage `blackouts`, and the meltdown
   `meltdown` object are ready; wait for the Mapbox package/token and the seven-screen design
   handoff. The zone picker is `/map?mode=zone_pick&max=3`; A's P-16 uses it with a fallback list.
   B's P-18 meltdown map reads the snapshot directly.
4. Gates/lootboxes/radar/meltdown sites: gate integration and the shop RPCs are ready
   (`rpc_gate_passed`, `rpc_purchase`, `rpc_use_item`); lootboxes/radar still wait for the
   reward/radar values. The radar scan should call `rpc_use_item('radar', null, key)` before
   revealing. The P-19 site scan calls `rpc_confirm_meltdown_fix`.

## Coordination

- Push a `b/*` branch; rebase on `main` before review.
- Log every contract change in `split.md` §10. Shared docs (`PRD`, `ARCHITECTURE`, `split.md`)
  change by agreement; `Phases`/`Memory` are append-only.
- The local audit is against `main`; keep this handoff current.
