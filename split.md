# Task Ops 5 — Parallel Implementation Split

> **Temporary working document.** Delete once G2 is stable (see §11).
> Product numbers: `docs/PRD.md`. Structure: `docs/ARCHITECTURE.md`.

Two developers, both full-stack, one repository, one shared database.

**This is a feature split, not a zero-coupling split.** Both developers edit `app_player` and both
can write migrations. This file makes that safe by fixing four seams: the JSON contract, the map
interface, the database migration rules, and the participant screen ownership.

---

## 1. Boundary

Shared, by agreement:

- the Postgres database and every migration;
- the JSON contract in §4;
- the Flutter app shell of `app_player` (owned by Dev A);
- the participant screen designs (shared: B designs the B-owned screens with A's input, no formal
  approval gate).

Owned separately:

- Dev A: `supabase/` core objects and RPCs, `app_player` shell and core, riddle/session/scoring/
  sabotage/leaderboard/economy screens, volunteer RPCs.
- Dev B: `app_player` map, lootbox, radar, gate and AR features; `app_staff` (volunteer + admin).

Runtime, both apps talk to the same Supabase project. The JSON contract is the only interface
between the two developers' code.

## 2. Ownership

### 2.1 Paths

| Path | Owner |
| --- | --- |
| `app_player/lib/main.dart`, `lib/core/`, `lib/data/`, `lib/ui/`, router | **Dev A** |
| `app_player/pubspec.yaml` | **Dev A**, except the Mapbox dependency/token define handed to **Dev B** |
| `app_player/lib/features/riddle/`, `session/`, `scoring/`, `sabotage/`, `leaderboard/`, `shop/`, `settings/`, `event_end/` | **Dev A** |
| `app_player/lib/features/map/`, `lootbox/`, `radar/`, `gate/`, `ar/` | **Dev B** |
| `app_staff/` | **Dev B** |
| `supabase/` core objects and RPCs (§2.2) | **Dev A** |
| `supabase/` lootbox, radar and gate objects/RPCs | **Dev B** |
| `supabase/functions/admin-teams/` | **Dev A** |
| `supabase/functions/admin-staff/` | **Dev B** |
| `.github/workflows/player.yml` | **Dev A** |
| `.github/workflows/staff.yml`, `db.yml` | **Dev B** |
| `docs/PRD.md`, `docs/Rules.md`, `docs/ARCHITECTURE.md` | shared, edit by agreement |
| `docs/Phases.md`, `docs/Memory.md`, `docs/POTENTIAL_ISSUES.md` | shared, append-only |
| `split.md` | shared, temporary |

Dev B never edits the shell, core, router, or `pubspec.yaml`, except the Mapbox
dependency/token define and the agreed `SnapshotEvents` public-topic fix; other package additions
are requested from Dev A. Dev A never edits Dev B's feature folders.

### 2.2 Database access

Both developers may read and write the database. To keep that from becoming a merge war:

- **A migration belongs to one feature.** File names carry the owner:
  `20261201_a_riddle_sessions.sql`, `20261201_b_lootboxes.sql`.
- **Never edit an applied migration.** Add another one.
- **A table's creator owns its structure.** The other developer may read it for debugging but
  changes it only through a migration in the owner's name and with a heads-up in §10.
- **RLS policies and indexes ship in the same migration as the table.**
- **`supabase db reset` must rebuild the whole schema and seed** from migrations at all times.
- **RPC ownership follows the feature.** Dev A owns everything that mutates core game state; Dev B
  owns lootbox, radar, gate, and the admin/volunteer UI. Admin RPCs that mutate core state are
  Dev A's, because they write A's tables.
- The apps still speak **RPC only**; neither client queries tables directly.

### 2.3 RPC ownership

| Owner | RPCs |
| --- | --- |
| Dev A | `rpc_server_time`, `rpc_team_login_name`, `rpc_team_me`, `rpc_event_snapshot`, `rpc_report_positions`, `rpc_zone_riddles`, `rpc_open_riddle`, `rpc_unlock_riddle`, `rpc_exit_riddle`, `rpc_staff_passcode`, `rpc_complete_task`, `rpc_cancel_claim`, `rpc_redeem_claim`, `rpc_claim_lookup`, `rpc_gate_passed`, `rpc_void_award`, `rpc_use_imposter`, `rpc_confirm_meltdown_fix`, `rpc_resolve_meltdown`, `rpc_purchase`, `rpc_use_item`, `rpc_leaderboard`, `rpc_admin_grant_imposter`, `rpc_admin_set_phase`, `rpc_admin_inject_sabotage`, `rpc_admin_cancel_sabotage`, `rpc_admin_correct_points`, `rpc_admin_correct_energy`, `rpc_admin_revoke_imposter`, `rpc_admin_void_award`, `rpc_admin_rotate_passcode`, `rpc_admin_events`, `rpc_admin_teams`, `rpc_admin_checkins`, `rpc_admin_standings`, `rpc_admin_audit`, `rpc_admin_positions`, `rpc_admin_meltdown` |
| Dev B | `rpc_open_lootbox`, `rpc_staff_me`, `rpc_admin_staff`, `rpc_admin_assign_station`, `rpc_admin_set_staff_active`, `rpc_admin_stations`, `rpc_admin_create_station`, `rpc_admin_update_station`, `rpc_admin_zones`, `rpc_admin_sabotages` |

## 3. What each side builds

### Dev A — core rules and backend

- Schema for events, teams, staff, zones, tasks, stations, sessions, intervals, claims, check-ins,
  ledgers, sabotages, meltdowns, economy, positions, outbox, audit.
- All core RPCs in §2.3, RLS, realtime outbox, `pg_cron` phases/rotations/meltdown ticks, FCM.
- Per-volunteer rotating staff passcode: server derivation/rotation, station scoping, pause audit,
  grace window, `rpc_staff_passcode`, `rpc_admin_rotate_passcode`, and the `rpc_unlock_riddle`
  verification change. Dev B only displays the caller's own code and enters it on a team's device.
- Participant shell: bootstrap, join, permissions, home/riddle list, riddle session, arrival, finish
  QR, hints, shop, leaderboard, imposter flow, event end, settings.
- Participant UI for A-owned screens; B-owned screens are designed by B with A's input.
- Volunteer RPCs (`claim_lookup`, `redeem_claim`).

### Dev B — spatial, loot, staff, gates

- Participant map: Mapbox style, zones, self, flags, blackouts, radar overlay, meltdown map mode,
  AR fallback.
- Lootboxes: spawn display, proximity, claim, reward reveal, already-looted, lootbox RPCs and tables.
- Radar: full-map reveal overlay and expiry; the server is A's `rpc_use_item('radar')` and the
  `radar_scans` table.
- Gates: engine, three mini-games, gate route used by riddles and lootboxes; calls A's
  `rpc_gate_passed` to record a cleared gate.
- Volunteer app (web): QR scan or typed claim code, claim lookup, point entry, own passcode display.
- Volunteer app shows the caller's own rotating passcode with a server-synced expiry; the code is
  station-scoped.
- Admin console: phase control, live map, imposter grant, sabotage injection, corrections, volunteer
  create/assign/deactivate, passcode view/force-rotate, audit, export.

**Mini-games unlock two things:** randomly locked riddles (before the riddle session starts) and
lootbox opening. Dev B owns the puzzle; Dev A's riddle session only requires that the gate record
exists. Dev A's `rpc_open_riddle` refuses a gated task until `gate_passed_at` is set.

## 4. Contract v2

Frozen before parallel work. Player-facing shapes are authoritative for Dev A's app; Dev B's map
consumes the same snapshot.

### 4.1 Transport and auth

- PostgREST RPC only, via `supabase_flutter`.
- Player: `rpc_team_login_name(name)` → `signInWithPassword(email, password)` → `rpc_team_me`.
  No email, no anonymous session.
- Staff: email + password; role seeded in `app_metadata.role`; `rpc_staff_me` returns the active
  staff row's role, which is authoritative.

### 4.2 Envelope and errors

- Success returns the payload object.
- Failure is a PostgREST error; `message` is a stable code, `details` is human text.
- Frozen codes: `not_authenticated`, `team_not_found`, `invalid_passcode`,
  `passcode_not_configured`, `session_not_active`, `another_session_active`, `task_not_revealed`,
  `task_already_completed`, `claim_not_found`, `claim_voided`, `claim_already_redeemed`,
  `not_staff`, `station_mismatch`, `award_failed`, `team_mismatch`, `arrival_required`,
  `phase_closed`, `rate_limited`, `already_looted`, `insufficient_energy`, `purchase_limit`,
  `not_imposter`, `no_imposter_power`, `gate_required`.

### 4.3 Formats

| Type | Format |
| --- | --- |
| ids | UUID v4 string |
| timestamps | ISO 8601 UTC |
| coordinates | decimal degrees, 6 dp |
| colours | `#RRGGBB` |
| enums | lowercase snake_case |
| points, energy | integers |
| `elapsed_seconds` | integer, floored |

### 4.4 Finish QR

```
TO5|<claim_id>|<team_id>|<task_id>|<elapsed_seconds>
```

Only `claim_id` is authority. No signature.

### 4.5 Player-facing RPCs

**`rpc_team_login_name(p_handle)`**

Unauthenticated. Resolves the handle the admin registered to the synthetic email used by
`signInWithPassword`. It never checks or returns a password.

```json
{ "login_email": "blue-falcons@teams.taskops.example" }
```

Errors: `team_not_found`.

**`rpc_team_me()`**

Authenticated. Returns the team header after login. One device per team is an operational rule, not
an app check.

```json
{ "team_id": "uuid", "name": "Team 7", "color": "#3FA9F5",
  "points": 0, "energy": 0, "is_imposter": false,
  "sabotage": { "id": "uuid", "kind": "zone_lockout", "state": "active", "ends_at": "..." } }
```

**`rpc_event_snapshot(p_seq)`**

`seq` is `broadcast_outbox.id`. Position rows always resync in full.

```json
{
  "seq": 42,
  "server_time": "2026-12-01T14:05:00Z",
  "event": { "id": "uuid", "phase": "live", "starts_at": "...", "ends_at": "..." },
  "team": { "team_id": "uuid", "name": "Team 7", "color": "#3FA9F5",
            "points": 430, "energy": 120, "is_imposter": false, "shield_until": null,
            "sabotage": null },
  "session": { "session_id": "uuid", "task_id": "uuid", "state": "active", "elapsed_seconds": 93 },
  "paused_sessions": [ { "session_id": "uuid", "task_id": "uuid",
                         "state": "paused", "elapsed_seconds": 240 } ],
  "zones": [ { "id": "uuid", "q": 1, "r": 0, "label": "A3",
               "state": "normal", "has_unread_riddle": true,
               "geom": { "type": "Polygon", "coordinates": [] } } ],
  "tasks": [ { "id": "uuid", "zone_id": "uuid", "state": "unlocked",
               "riddle_md": "...", "base_points": 100,
               "lat": null, "lng": null,
               "gate_required": false, "gate_passed": true } ],
  "blackouts": [ { "zone_ids": ["uuid"], "ends_at": "...", "reason": "rotation" } ],
  "meltdown": null,
  "lootboxes": [ { "id": "uuid", "lat": 0.0, "lng": 0.0, "status": "available" } ],
  "shop": { "items": [ { "code": "radar", "name": "Radar", "cost": null, "purchase_limit": null } ],
            "owned": [ { "code": "shield", "qty": 1 } ] },
  "leaderboard": { "top": [ { "rank": 1, "name": "Team 2", "points": 500 } ],
                   "self": { "rank": 4, "points": 430 } }
}
```

When a meltdown is active, `meltdown` is:

```json
{ "id": "uuid", "state": "active", "expires_at": "...", "penalty_pct": 15,
  "sites": [ { "id": "uuid", "label": "North", "state": "red",
               "lat": 0.0, "lng": 0.0 } ] }
```

`zones[].geom` is a GeoJSON geometry. The player model exposes it as
`ZoneView.geom`; `GameSnapshot` exposes `blackouts`, `meltdown`, `lootboxes`, `shop`, and
`TeamHeader.shieldUntil`.

**`rpc_report_positions(p_fixes)`**

```json
{ "accepted": 2, "zone_id": "uuid",
  "unlocked_task_ids": ["uuid"], "arrived_task_ids": ["uuid"],
  "session_elapsed_seconds": 93 }
```

**`rpc_zone_riddles(p_zone_id)`**

```json
{ "zone_id": "uuid", "label": "A1",
  "tasks": [ { "id": "uuid", "riddle_md": "...", "base_points": 100,
               "state": "unlocked", "gate_required": true, "gate_passed": false } ] }
```

**`rpc_open_riddle(p_task_id)`**

```json
{ "session_id": "uuid", "task_id": "uuid", "state": "active",
  "entered_at": "...", "elapsed_seconds": 0 }
```

Error `gate_required` if `gate_required = true` and `gate_passed = false`.

**`rpc_unlock_riddle(p_session_id, p_passcode)`**

```json
{ "session_id": "uuid", "state": "paused", "elapsed_seconds": 150 }
```

**`rpc_complete_task(p_session_id)`**

```json
{ "claim_id": "uuid", "code": "ABC123",
  "qr_payload": "TO5|uuid|uuid|uuid|150",
  "created_at": "...", "elapsed_seconds": 150 }
```

**`rpc_cancel_claim(p_claim_id)`**

```json
{ "claim_id": "uuid", "state": "voided" }
```

**`rpc_claim_lookup(p_code default null, p_claim_id default null)`** — staff

Caller passes exactly one key: the typed short code, or the claim id parsed from the finish QR
(`TO5|<claim_id>|...`). Passing both or neither returns `invalid_input`. The response carries the
current event phase and the same multipliers used by redeem so the volunteer can see a projected
base score before entering points.

```json
{ "claim_id": "uuid", "state": "live",
  "event_id": "uuid", "event_phase": "live",
  "team": { "id": "uuid", "name": "Team 7", "color": "#3FA9F5" },
  "task": { "id": "uuid", "zone_label": "A3", "base_points": 100 },
  "elapsed_seconds": 150,
  "time_mult": 0.8, "rush_mult": 1.0, "projected_total": 80 }
```

**`rpc_redeem_claim(p_claim_id, p_quality, p_volunteer_points)`** — staff

```json
{ "checkin_id": "uuid", "team_id": "uuid", "task_id": "uuid",
  "elapsed_seconds": 150, "base_points": 100,
  "time_mult": 0.9, "rush_mult": 1.0, "volunteer_points": 20,
  "total": 110, "team_total": 540, "energy_awarded": 50, "energy": 90 }
```

`p_volunteer_points` must be 0–100 (`invalid_points`); `p_quality` is optional text up to 120
characters (`invalid_quality`). A replay of an already-redeemed claim returns the existing award
before the zone-block guard, so a retry after a sabotage starts stays idempotent.

A task in an active sabotage blackout is refused with `zone_blocked` unless the team is the
imposter or has an active shield.

**`rpc_gate_passed(p_task_id, p_elapsed_s)`** — Dev B's gate calls it; Dev A owns the write

```json
{ "task_id": "uuid", "gate_passed_at": "..." }
```

**Radar** — `rpc_use_item('radar', null, key)`; one per team, 30 seconds.

An existing `active` row with `expires_at <= now()` is cleared in the same transaction before the
new scan is inserted. No separate `rpc_radar_scan` exists.

```json
{ "item_code": "radar", "effect": "radar", "expires_at": "...",
  "teams": [ { "team_id": "uuid", "name": "Team 2", "color": "#F5A623",
               "lat": 0.0, "lng": 0.0, "accuracy_m": 12, "updated_at": "..." } ] }
```

**`rpc_open_lootbox(p_lootbox_id, p_idempotency_key)`** — Dev B

```json
{ "reward": { "kind": "energy", "amount": 30 }, "energy": 150 }
```

**`rpc_purchase(p_item_code, p_idempotency_key)`**

```json
{ "item_code": "radar", "qty": 1, "energy": 80 }
```

Errors: `team_not_found`, `event_not_live`, `item_not_found`, `item_not_configured`,
`purchase_limit_reached`, `insufficient_energy`, `idempotency_key_required`.

**`rpc_use_item(p_item_code, p_target, p_idempotency_key)`**

`p_target` is the task id for a hint; null for shield/radar.

```json
{ "item_code": "shield", "effect": "active", "shield_until": "..." }
{ "item_code": "hint", "effect": "hint", "task_id": "...", "hint": "...", "already_used": false }
{ "item_code": "radar", "effect": "radar", "expires_at": "...", "teams": [] }
```

A hint on the same task returns the existing hint with `already_used: true` and consumes nothing.
The radar effect is consumed here and returns the captured team positions; B's overlay renders that
payload for 30 seconds.
Errors: `team_not_found`, `event_not_live`, `item_not_found`, `item_not_owned`,
`item_not_configured`, `shield_active`, `task_not_found`, `hint_not_available`,
`idempotency_key_required`.

**`rpc_use_imposter(p_kind, p_zone_ids)`**

`p_kind` is `zone_lockout` or `reactor`; the reactor starts the meltdown and ignores
`p_zone_ids`. The team must be an imposter, the event live/rush, and `imposter_unlock_minute` must
have passed. One power per team; a retry returns the existing active sabotage.

```json
{ "sabotage_id": "uuid", "kind": "zone_lockout", "ends_at": "..." }
{ "sabotage_id": "uuid", "kind": "reactor", "ends_at": "..." }
```

Errors: `not_imposter`, `imposter_locked`, `no_imposter_power`, `event_not_live`, `zone_required`,
`too_many_zones`, `zone_not_found`, `meltdown_config`, `meltdown_active`.

**`rpc_confirm_meltdown_fix(p_site_qr)`**

A team at the site clears it. The site QR is the authority; the team must be within the site
proximity. The first two distinct teams/sites turn the sites green; the second clear resolves the
meltdown and pays the clearing teams.

```json
{ "site_id": "uuid", "state": "green", "meltdown_state": "active" }
{ "site_id": "uuid", "state": "green", "meltdown_state": "resolved" }
```

Errors: `site_not_found`, `meltdown_not_active`, `site_already_green`, `team_already_fixed`,
`site_too_far`, `imposter_cannot_fix`, `meltdown_config`.

**`rpc_resolve_meltdown(p_meltdown_id, p_outcome)`** — admin/server

`p_outcome` is `resolved` or `failed`; the cron calls it at the expiry. Failure applies the current
penalty to every non-imposter team and pays the imposter; success pays the clearing teams per the
split rule.

```json
{ "meltdown_id": "uuid", "state": "failed", "penalty_pct": 25 }
```

Errors: `meltdown_not_found`, `meltdown_not_active`, `invalid_outcome`.

**`rpc_leaderboard()`**

```json
{ "top": [ { "rank": 1, "name": "Team 2", "points": 500 } ],
  "self": { "rank": 4, "points": 430 } }
```

Admin RPCs are frozen by name in §2.3. Payloads are Dev A's to define and are additive-only.

### 4.6 Realtime

Topics:

```
ev:{eventId}:public
ev:{eventId}:team:{teamId}
ev:{eventId}:staff
```

Every message is an invalidation, not state:

```json
{ "type": "award.redeemed", "at": "..." }
```

Types: `sabotage.started`, `sabotage.resolved`, `meltdown.started`, `meltdown.tick`,
`meltdown.site_cleared`, `meltdown.resolved`, `meltdown.failed`, `blackout.changed`,
`rush.started`, `phase.changed`, `award.redeemed`, `energy.changed`, `session.paused`,
`passcode.rotated`.

Clients call `rpc_event_snapshot(last_seq)` on any message.

### 4.7 Admin Edge Function

Dev A owns `admin-teams`; Dev B calls it from the admin console with the admin JWT. The platform
verifies the JWT, and the function checks `app_metadata.role = 'admin'`.

```
POST /functions/v1/admin-teams
{ "action": "create_team", "event_id": "uuid", "name": "Blue Falcons", "password": "...", "color": "#3FA9F5" }
{ "action": "reset_team_password", "team_id": "uuid", "password": "..." }
```

Success returns `{ "team": { "id", "name", "login_name", "login_email", "color" } }` for create and
`{ "ok": true }` for reset. Errors are stable codes: `invalid_input`, `team_exists`,
`auth_user_failed`, `team_insert_failed`, `team_not_found`, `password_update_failed`, `not_admin`.

### 4.8 Admin RPC payloads (A)

These mutating calls are implemented. The admin **read** calls below are also implemented; they are
not audited (they are polls).

```
rpc_admin_set_phase(p_event_id uuid, p_phase event_phase, p_reason text default null,
  p_expected_phase event_phase default null)
{ event_id, phase, previous, changed }

rpc_admin_correct_points(p_team_id uuid, p_delta integer, p_reason text)
{ team_id, delta, team_total }

rpc_admin_correct_energy(p_team_id uuid, p_delta integer, p_reason text)
{ team_id, delta, team_energy }

rpc_admin_grant_imposter(p_team_id uuid, p_reason text default null)
{ team_id, is_imposter, changed }

rpc_admin_revoke_imposter(p_team_id uuid, p_reason text default null)
{ team_id, is_imposter, changed }

rpc_admin_inject_sabotage(p_team_id uuid, p_kind public.sabotage_kind, p_zone_ids uuid[], p_reason text default null)
{ sabotage_id, team_id, kind, ends_at }

rpc_admin_cancel_sabotage(p_sabotage_id uuid, p_reason text)
{ sabotage_id, state, changed }  -- also clears the imposter flag

rpc_admin_void_award(p_checkin_id uuid, p_reason text)
{ checkin_id, team_id, delta, team_total, energy_delta, energy, changed }

rpc_admin_events()
[ { id, name, phase, starts_at, ends_at, timezone, campus_bbox } ]

rpc_admin_teams(p_event_id uuid)
[ { id, event_id, name, color, points, energy, is_imposter, shield_until,
    login_name, created_at } ]

rpc_admin_checkins(p_event_id uuid)
[ { id, team_id, team_name, task_id, riddle_md, station_id, station_name,
    elapsed_seconds, quality, volunteer_points, base_awarded, time_mult,
    rush_mult, total, energy_awarded, created_at, voided } ]

rpc_admin_standings(p_event_id uuid)
[ { rank, team_id, name, color, points, energy, is_imposter } ]

rpc_admin_audit(p_limit integer default 100)
[ { id, actor_uid, action, payload, created_at } ]
```

Errors include `not_admin`, `reason_required`, `event_not_found`, `team_not_found`,
`checkin_not_found`, `points_below_zero`, `energy_below_zero`, `sabotage_active`, `invalid_limit`,
and `phase_changed` when the caller's expected current phase is stale. Phase corrections/voids are
audited and broadcast on the team topic; phase changes publish to the public and every team topic.

### 4.9 Staff passcode (additive)

`rpc_staff_passcode()` — active staff only. Returns the caller's **own personal** rotating
passcode. The code never appears in `rpc_event_snapshot`, and an admin cannot read another
volunteer's code. Codes live in the RLS-denied `staff_passcodes` table, scoped to the event; the
5-minute window and the event epoch are server-owned.

```json
{ "code": "...", "expires_at": "...", "server_time": "...", "interval_seconds": 300,
  "event_id": "uuid", "event_name": "Event" }
```

`interval_seconds` is 300 (5 minutes). The code length/format, post-rotation grace, and attempt
limit are open in `PRD.md` §8. The demo seed sets `staff_passcode_interval_s` = 300,
`staff_passcode_digits` = 6, `staff_passcode_grace_s` = 30, and
`staff_passcode_attempts_per_minute` = 10 as test placeholders; an event without all four keys
fails with `passcode_not_configured`.

`rpc_admin_rotate_passcode()` — admin only. Bumps `events.staff_passcode_epoch`, regenerates every
code, audits `admin.rotate_passcode`, and broadcasts `passcode.rotated` on the staff topic.

```json
{ "event_id": "...", "rotated_at": "...", "epoch": 1, "interval_seconds": 300 }
```

`rpc_unlock_riddle(p_session_id, p_passcode)` resolves the code to an active staff row. A
volunteer code is rejected outside that volunteer's station; an admin code works at any station.
The pause is audited as `riddle.paused` with the staff actor, team, task, and station, and is
broadcast on the team and staff topics. Passcode failures return an error object instead of
raising so the rate-limit counter commits:

```json
{ "error": "invalid_passcode" | "station_mismatch" | "rate_limited" }
```

`rpc_exit_riddle(p_session_id, p_passcode)` is the lost-team escape hatch. It uses the same code
resolution and pause path but skips the station check, so any active volunteer can stop the clock
and let the team try another riddle. It voids a live claim, closes the interval, audits
`riddle.exited` with the code owner's station and the task station, and broadcasts
`session.paused` with `reason: "exit"`. It shares the `unlock:team`/`unlock:staff` rate limits;
errors are `invalid_passcode` or `rate_limited`.

`not_authenticated`, `session_not_active`, and `passcode_not_configured` still raise. The player
repository maps the `error` object to the same user-facing messages. The pg_cron job
`taskops-rotate-passcodes` runs every minute for live/rush events and broadcasts the new window.

### 4.10 Staff provisioning

Volunteer accounts are admin-created. `admin-staff` is an Edge Function that verifies the admin JWT
before using `service_role`; `admin-teams` covers teams only. Owner: **Dev B** (approved by A + B).
Actions: `create_volunteer` (returns a one-time password), `reset_volunteer_password` (returns a
new one), `bulk_create_volunteers`, `assign_station`, `deactivate_volunteer`. A volunteer belongs to
one station; a station can have several volunteers.

### 4.11 Staff profile (additive)

`rpc_staff_me()` — authenticated staff. Returns the caller's active staff row and station; the
staff and station tables stay RLS-denied.

```json
{ "staff_id": "...", "role": "volunteer", "display_name": "...",
  "station_id": "...", "station_name": "..." }
```

Errors: `not_authenticated`, `not_staff` (inactive, team, or unassigned volunteer). An admin has
`station_id` and `station_name` null. The staff app calls this after auth and on restore; a
deactivated or unassigned staff row signs the app out.

## 5. Map interface

The map is Dev B's, but three of Dev A's screens use it. Freeze this seam:

- **Route:** `/map`, pushed as a child. It reads the current snapshot. It accepts only the
  `mode=zone_pick` query and an optional `RadarOverlay` route extra from the shop's radar use; all
  other map data is derived from the snapshot.
- **Selection mode:** `/map?mode=zone_pick&max=3`. Returns the chosen zone ids through
  `GoRouter.pop`. Dev A's sabotage screen owns the flow; B owns the selection rendering.
- **Meltdown mode:** derived from `snapshot.meltdown`; no call from A to B.
- **Radar overlay:** the shop's radar use passes a short-lived `RadarOverlay` (captured teams +
  expiry) as the route extra; the map draws it until expiry. The map does not read `radar_scans`
  directly.
- **Position:** read from the core `LocationService` owned by A. B never starts its own GPS stream.
  The map reads `LocationService.latest` for the current fix and may listen to
  `LocationService.fixes` for updates; the tracker and map share the same feed.
- **LocationService:** `Stream<PositionFix> fixes`, `PositionFix? latest`, `start()`, `stop()`,
  `dispose()`. It is provided at the app root and starts after the location permission is granted.
- **Lootbox markers:** rendered from `snapshot.lootboxes`; the claim bottom sheet is B's.

## 6. Participant app screens

Screen designs are shared. B designs the B-owned screens (P-05, P-11, P-12, P-14, P-18, P-19,
P-23) with A's input, with no formal approval gate. Implementation owner is the last column.

| ID | Screen | Purpose | Owner |
| --- | --- | --- | --- |
| P-01 | Splash / bootstrap | restore session, clock sync, first snapshot | A |
| P-02 | Team login | team name and password, submit | wrong name or password; no email or join code | A |
| P-03 | Permissions | location rationale for the player; camera only on B's scan surfaces | granted, denied, permanently denied with "open settings" | A |
| P-04 | Home / riddle list | team header, riddles grouped by zone, paused sessions, FABs | A |
| P-05 | Map | Mapbox basemap, zones, self, flags, lootboxes, blackouts | B |
| P-06 | Zone sheet | riddles in a zone with locked/unlocked state | A |
| P-07 | Riddle session (locked) | riddle text, live timer, hint, map FAB, Complete task | A |
| P-08 | Arrival state | "you're here", exact marker reveal (state of P-07) | A |
| P-09 | Finish QR | full-screen QR, team, task, elapsed; back cancels | A |
| P-10 | Hint sheet | purchase and reveal an extra clue | A |
| P-11 | Lootbox | proximity, open animation, gate, reward, already looted | B |
| P-12 | Gate / mini-game | code debug, wire routing, terminal | B |
| P-13 | Shop | energy balance, items, purchase confirmation | A |
| P-14 | Radar overlay | all teams on the map, countdown, expiry | B |
| P-15 | Leaderboard | standings, own rank, rush masking | A |
| P-16 | Imposter / sabotage | status, choose zone block or reactor, confirm | A |
| P-17 | Zone picker | select up to three zones on the map | A on B's map |
| P-18 | Meltdown | full-screen red state, two sites, countdown | B |
| P-19 | Site QR scan | camera scan, opens the site mini-game | B |
| P-20 | Profile / settings | team info, sound and haptics, attribution, about | A |
| P-21 | Event ended | final standings and team result | A |
| P-22 | Global error / offline | banner, retry, stale badge | A |
| P-23 | AR lootbox scan | camera fallback for a lootbox | B |

**Modals and sheets** that also need designs: staff passcode entry, purchase confirmation, gate
result, radar purchase confirmation, task-complete confirmation, network banner.

## 7. Contract change policy

- Additive only during parallel work.
- A breaking change needs both developers, the same day, and a re-run of every gate.
- Every change is logged in §10 with date and initials.
- Dev A's app ignores unknown fields; Dev B's map does the same.

## 8. Sequence

Gate 0 is still open. B started 1B.0–1B.2 by agreement because A's schema, RPCs, shell, and
position service are live; the remaining B surfaces still depend on them.

### Stage 0 — Core and contract (Dev A only)

1. Freeze this contract.
2. Dev A: repository scaffold, local Supabase, baseline schema and RLS, core RPC stubs with
   fixtures, seed skeleton, PostGIS grid, position ingestion, player shell + core, map route stub.
3. **Gate 0:** the player app runs on fixtures; every frozen payload matches this file; the map
   route and `LocationService` interfaces exist; the staff app skeleton builds.
4. Agree the remaining B-owned screen designs; Gate 0 stays open until 0.14 is signed.

### Stage 1 — Parallel build (Gate 0 open by agreement)

A implements core rules and the riddle/sabotage/scoring UI. B implements map, lootbox, radar,
gates, AR, and the staff apps from the shared design work. Both run against the same local database.

### Stage 2 — Integration gates

| Gate | Passes when |
| --- | --- |
| G1 | A reports position; server returns the correct zone; map and riddle list agree |
| G2 | A opens a gated riddle after B's gate; pauses with the passcode; completes; B scans and scores |
| G3 | A triggers both sabotages; B's map enters meltdown; two teams clear two sites |
| G4 | Lootbox race yields one winner; radar reveals and expires |
| G5 | Full dry run: phases, rush masking, backups, data drop, export |

## 9. Parallel working rules

- Branches: `a/<topic>` and `b/<topic>`; merge to `main` daily.
- Never edit a path you do not own. Request shell or package changes from Dev A; agreed cross-owner
  fixes are logged in §10.
- No code copied between features; use the contract.
- Both run `flutter analyze` and their tests before a PR.
- Dev A runs pgTAP for core RPCs; Dev B runs pgTAP for lootbox/radar/gate.
- Never edit an applied migration.
- Mapbox tokens come from one repository secret; neither app commits one.
- Docs: append to `Memory.md`, keep both lines on conflict; `PRD`/`ARCHITECTURE` changes need both.
- An undecided product value stays unset (`null`), never guessed.

## 10. Change log

| Date | Change | By |
| --- | --- | --- |
| 2026-12-01 | Contract v1 frozen | A + B |
| 2026-12-01 | Feature split adopted; DB shared; gates added; contract v2 frozen | A + B |
| 2026-12-02 | Staff decisions approved: per-volunteer rotating passcode, station-scoped volunteer code, admin code any station, pause audit, one station per volunteer, many volunteers per station, admin creates/assigns/deactivates, typed claim fallback; `rpc_staff_passcode` + `rpc_admin_rotate_passcode` added to A; `admin-staff` to B | A + B |
| 2026-12-02 | Snapshot team/session field names aligned; map layers and `LocationService` typed; admin mutating payloads documented; run length 3–4 h | A |
| 2026-12-03 | `rpc_staff_me` added to B for the auth gate: active staff row, role, display name, and station; `not_staff` for inactive or team accounts | A + B |
| 2026-12-03 | B authored for A review: `staff_volunteer_station_required` invariant so a volunteer cannot have a NULL station; A should also harden the claim guards with `is distinct from` | B (A to review) |
| 2026-12-03 | A handed the Mapbox package/token/build wiring and B-owned map designs to B; B may edit `app_player/pubspec.yaml` for `mapbox_maps_flutter` and the `MAPBOX_ACCESS_TOKEN` define | A + B |
| 2026-12-03 | B fixed `SnapshotEvents` to subscribe to `ev:{eventId}:public` as well as the team topic, so sabotage/meltdown blackouts and phase changes reach every client without a second realtime path | A + B |
| 2026-12-03 | B opened `b/map-foundation` (PR #32, draft): Mapbox 3.36.1, map screen/cubit/surface, zone picker, and the public-topic fix; manual token/device check pending | B |
| 2026-12-03 | 1A.12 staff passcode: `staff_passcodes` + event epoch, `rpc_staff_passcode`, `rpc_admin_rotate_passcode`, `rpc_unlock_riddle` station scope/audit/rate limit; passcode failures return `{error}` so attempts commit | A |
| 2026-12-03 | 1A.7 shop/energy: `items` catalog, `rpc_purchase`, `rpc_use_item` (idempotent item uses), task energy award, and the shop snapshot `purchase_limit` | A |
| 2026-12-03 | 1A.8 imposter/sabotage: `rpc_use_imposter` zone block, admin inject/cancel, sabotage blackouts, shield/imposter scoring exemption, `team.sabotage` snapshot | A |
| 2026-12-04 | Volunteer claim scoring + admin core: `rpc_claim_lookup` accepts code or scanned claim id and returns event/multipliers/projection; redeem validates points/quality and replays before the blackout guard; `rpc_staff_passcode` returns the event id/name; staff web adds scan/typed scoring, passcode countdown/rotate, and phase control | B |
| 2026-12-04 | PR #32 merged (`556f802`): Mapbox map foundation, public-topic invalidation, publishable-key checks, and GitHub build artifacts; manual token/device check remains | B |
| 2026-12-03 | 1A.9 meltdown: reactor start, two site QRs, proximity fix, payout/penalty split, resolve tick, `rpc_confirm_meltdown_fix`/`rpc_resolve_meltdown` | A |
| 2026-12-04 | Imposter marker: natural zone-block expiry and meltdown resolution/failure clear `teams.is_imposter`; an admin cancel returns the power and keeps the marker | A |
| 2026-12-04 | Admin map reads: `rpc_admin_positions(event_id, updated_since)` returns latest team positions for B's live map; `rpc_admin_meltdown(event_id)` returns the latest meltdown and both site QR codes for P-19 | A + B |
| 2026-12-04 | Radar/shield limits: one radar per team, 30 s active scan written by `rpc_use_item` and returned with the captured team positions; one shield per team | A |
| 2026-12-04 | Shop use UI: owned shield/radar use via `rpc_use_item`; shield expiry and radar 30 s team-list sheet | A |
| 2026-12-05 | Zone model: the demo moved from named POI polygons to a hexagonal grid over the VIT campus bbox (`generate_zone_grid_bbox`, `ST_HexagonGrid`, 100 m edge placeholder, labels `Z01…`); position resolution stays `ST_Contains`, `q/r` are opaque IDs. The two tasks stay at the Tennis Court and Academic Block 3 and snap to the nearest hex. Follow-up to PR #42 | A + B |
| 2026-12-05 | VIT map viewport (campus-bounded panning, dark outside mask), 17 POI zones, and QR auto-close after scoring; the basic player→volunteer score loop is verified. PR #42 merged (`9d53bea`) | B |
| 2026-12-05 | Lost-team exit: `rpc_exit_riddle` uses the pause path without the station check; any active volunteer can stop the clock so the team can open another riddle. Audited `riddle.exited`; station-scoped `rpc_unlock_riddle` is unchanged | A |
| 2026-12-05 | Player map: Mapbox night preset, 70-zone demo hex grid, and a shop→map radar overlay with 30 s expiry; `/map` accepts the optional `RadarOverlay` extra. The radar list sheet is removed | A + B |
| 2026-12-05 | Admin console: teams UI over `rpc_admin_teams`/`admin-teams`; `0034_b_admin_console` station/staff/zones/sabotage RPCs; `admin-staff` Edge Function (active admin row, volunteer create/reset); audit CSV; no-package live map; sabotage UI. `022_admin_console` has 50 assertions and passes with the lootbox suite (458 assertions, 23 files) | B |
| 2026-12-05 | Contract: added admin console reads `rpc_admin_stations`, `rpc_admin_staff`, `rpc_admin_zones`, `rpc_admin_sabotages` and mutations `rpc_admin_create_station`, `rpc_admin_update_station`, `rpc_admin_assign_station`, `rpc_admin_set_staff_active`; assignment/deactivation clear passcodes and broadcast `staff.updated` | B |
| 2026-12-05 | Lootboxes: `20261205160000_b_lootboxes` adds gate ids, per-team claim idempotency, gate passes, `spawn_lootboxes`/admin wrapper, `rpc_lootbox_gate_passed`, `rpc_open_lootbox`, and expanded snapshot fields. The seed spawns 3 demo boxes with placeholder radius/weights; P-11 and map tap/banner are live. Local DB **408** assertions/22 files, player **187** tests | B |
| 2026-12-05 | PR #45 lootboxes and PR #46 admin console merged; remote 36 migrations, 3 demo lootboxes, and deployed `admin-staff`/`admin-teams`. Player `0.0.7-alpha` (1010) and the staff web build are ready | A + B |
| 2026-12-06 | Fog of war: `zone_visits` marks zones explored from `rpc_report_positions`; the snapshot sends `explored` and hides unread-riddle hints until visited. Unexplored zones render cloudy with no label; normal zone taps no longer open a riddle sheet, while the zone picker still selects | A + B |

## 11. When to delete this file

Delete `split.md` when G2 passes repeatedly without contract edits, the playable-event phase passes,
and the contract examples have moved into `docs/ARCHITECTURE.md`.
