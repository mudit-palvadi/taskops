# Dev B handoff — Gate 0 status

Temporary working note, like `split.md`. Delete once Gate 0 is signed off. Last updated
**2026-12-02** on `main` plus the map-interface changes.

## Ready now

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
- **Admin mutating calls:** payloads for `rpc_admin_set_phase`, `rpc_admin_correct_points`,
  `rpc_admin_grant_imposter`, and `rpc_admin_void_award` are documented in `split.md` §4.8.
- **Demo fixture:** `docs/DEMO_EVENT.md` has a live remote event, 12 zones, 3 tasks, Demo Team
  (`TaskOpsDemo2026!`), a demo volunteer (`TaskOpsVol2026!`), and the passcode `taskops`.

## Still blocking

| Blocker | Owner | Notes |
| --- | --- | --- |
| Mapbox package + token | A + B | B provides the public token; A adds `mapbox_maps_flutter` to `app_player/pubspec.yaml` and the Codemagic/`--dart-define` wiring. B must not edit `pubspec.yaml`. |
| B screen designs | A + B | P-05, P-11, P-12, P-14, P-18, P-19, P-23 are requirements, not handed-over designs. Agree whether A hands them over or B designs and A approves. |
| Admin read RPCs | A | No RPC yet for events, teams, check-ins, audit, or standings. 1B.5/1B.7/2B.6 cannot list the data they must act on. |
| `rpc_gate_passed` | A | 3A.1; needed for 3B.5/3B.6. The gate engine and mini-games can start before it. |
| Shop/items, imposter, meltdown | A + product | `rpc_purchase`/`rpc_use_item`, `rpc_use_imposter`/`rpc_admin_inject_sabotage`, and meltdown RPCs are not implemented. |
| Product values | A + B | Lootbox weights/radius, radar duration/identity, zone-block duration, meltdown split/scope/sites, item costs. See `PRD.md` §8. |
| B CI/deploy | B | `staff.yml`/`db.yml` are not in `.github/workflows`; the staff web deploy is not documented. |

## Safe starting order

1. Volunteer web (1B.4): claim lookup/redeem are live; use the demo event.
2. Admin shell + phase control/live map (1B.5): the mutating phase call and `rpc_admin_positions`
   (B-owned) are available; the team/event lists still need A's read RPCs.
3. Map (1B.1/1B.2): position and snapshot layers are ready; wait for the Mapbox package/token and
   the seven-screen design handoff.
4. Gates/lootboxes/radar: start the engines; integration waits for A's gate/shop RPCs and the open
   product values.

## Coordination

- Push a `b/*` branch; rebase on `main` before review.
- Log every contract change in `split.md` §10. Shared docs (`PRD`, `ARCHITECTURE`, `split.md`)
  change by agreement; `Phases`/`Memory` are append-only.
- The local audit was done against `main`; B's unpublished doc ideations are not visible here.
