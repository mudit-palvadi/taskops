# Task Ops 5 — System Architecture

**Role:** structure. This file owns services, providers, data model, flows, and structural decisions.
**Status:** Final, pending the open values in `PRD.md` §8.
**Product spec:** `PRD.md` · **Plan:** `Phases.md` · **Progress:** `Memory.md` · **Risks:** `POTENTIAL_ISSUES.md`
**Hard constraints:** build cost $0, run cost $0, Flutter client, 12–15 teams per run.

---

## Contents

1. [Overview](#1-overview)
2. [Core loop](#2-core-loop)
3. [Stack](#3-stack)
4. [System architecture](#4-system-architecture)
5. [Data model](#5-data-model)
6. [Game rules](#6-game-rules)
7. [Client architecture](#7-client-architecture)
8. [Staff surfaces](#8-staff-surfaces)
9. [Security and fairness](#9-security-and-fairness)
10. [Operations](#10-operations)
11. [Build order](#11-build-order)
12. [Appendix](#12-appendix)
13. [Configuration keys](#13-configuration-keys)

---

## 1. Overview

Task Ops 5 turns a campus treasure hunt into a zone-based strategy game. Teams explore a
named-place map, enter riddles, guess where each one points, complete physical tasks at volunteer
stations, open shared lootboxes, and deploy sabotages against each other.

### 1.1 Scale

| Dimension | Value |
| --- | --- |
| Teams per run | 12–15, one device each |
| Staff | 3 × the number of riddles |
| Player devices | 12–15 (one per team) |
| Staff devices | one per volunteer, plus one admin |
| Network | every device on its own strong cellular data; campus wifi is not assumed |
| Zone model | hex zone grid (demo: 80 m edge clipped to the play-area outline); final cell size not yet confirmed |
| Run length | **not yet confirmed** |
| Number of riddles | 12–15 (may change; staff = 3×) |

Every capacity limit on the chosen platform is far above this load. The architecture is therefore
optimized for **correctness and operability**, not throughput.

### 1.2 Targets

Qualitative only, because no latency or throughput figure has been agreed:

- Actions feel immediate over cellular; volunteers never wait on a spinner to score a team.
- Reconnect never duplicates an award.
- Scores are 100% server-computed and replayable from the ledger.
- One admin can run the event from a single screen.

### 1.3 Non-goals

No iOS distribution (Apple's annual fee breaks the cost constraint; the code stays iOS-compatible).
No background location. No microservices, Kubernetes, or self-hosted map server. No ML. No web app
for players. No push-based leaderboard streaming. No offline basemap. **No anti-spoofing or
anti-camping mechanics** — neither is a threat for this event.

---

## 2. Core loop

### 2.1 Riddle session

```
zone entry ──▶ riddle list ──▶ OPEN RIDDLE
                                 interval starts, entered_at = server now()
                                 screen locked; map pushes over it from a FAB
                                        │
                        staff passcode ──▶ interval closes, screen unlocked, session paused
                                        │
                        open another riddle ──▶ allowed while this one is paused
                                        │
                        re-enter this riddle ──▶ new interval, clock resumes
                                        │
                                 COMPLETE TASK ──▶ claim + QR
                                        │
                            back from QR ──▶ claim voided, clock keeps running
                                        │
                        volunteer scans ──▶ enters points ──▶ final score
```

1. The app reports position. The server resolves the zone with PostGIS and returns the riddles
   unlocked for zones within the reveal radius.
2. Riddles are listed with **text only**. Coordinates are never sent in any payload or exposed by
   any readable table. The riddle is the clue.
3. Entering a riddle opens a **session** and its first interval. The screen is locked: in-app
   navigation back to the list or home is blocked. Leaving requires a staff passcode, typed by a
   staff member. Any volunteer can authorize leaving (the station volunteer can pause); that
   closes the interval and pauses the session.
4. A floating map button at the bottom of the riddle page **pushes the map over it** as a child
   route. The riddle stays open underneath, the session is unchanged, and the clock keeps running.
   Backing out of the map returns to the riddle; it never returns to the list.
5. While a riddle is paused, the team may open a different riddle. Re-entering a paused riddle opens
   a new interval and resumes its clock. Only one session can be **active** at a time.
6. When a fresh fix lands inside the arrival radius, the server reveals the task marker and the app
   says "you're here — find the volunteer".
7. The team completes the task and hands the device to the volunteer, who presses **Complete task**.
   That creates a **claim** stamped with the server time and renders a QR containing the elapsed
   time, team id, and task id.
8. If the QR page is left with the back icon, the claim is voided, the QR disappears, and the team
   returns to the riddle with the clock still running. The volunteer pressing Complete task again
   creates a new claim with a new timestamp.
9. The volunteer scans the QR with the volunteer app and enters the team's task points. The server
   computes the final score from those points, the task's base points, and the claim timestamp.

**The clock is a sum of server-timestamped intervals, never a local counter.** Opening or resuming
starts an interval; the passcode ends it. Elapsed is the sum of closed intervals plus the open one,
recomputed on every tick. Turning the device off, killing the app, or a wrong device clock cannot
change it, because the only way to close an interval is a staff passcode or a finish. The scored
time is `sum(intervals)`, where the final interval ends at `claim.created_at`.

**The QR is not proof.** The volunteer's confirmation and point entry are. A claim made before the
task was actually done is voided the moment the QR is dismissed, and the volunteer generates a new
one at the real finish.

### 2.2 Zone block

The imposter selects up to **3 zones**. Every team inside is notified and cannot be awarded for
tasks there for **5–10 minutes**. Only the imposter team and a team with an active Sabotage Shield
may still score in those zones. Enforcement lives in the award RPC, not the UI.

### 2.3 Reactor meltdown

1. The imposter triggers it. Every team except the imposter and a shielded team gets a notification
   and the app enters the `meltdown` map state: normal layers are detached and exactly two red sites
   are shown. An active Sabotage Shield absorbs the meltdown and is spent; its team stays on the
   normal map and gets a shield-used alert.
2. Each site carries a printed static QR. Scanning it on site opens a mini-game.
3. Completing the mini-game marks that site green. Completion requires a fresh position fix within
   the site proximity radius (value to be confirmed) and is recorded per team and per site.
4. When both sites are green the meltdown resolves, clients return to the normal map, and the two
   clearing teams are credited.
5. If the **8-minute** clock expires first, the meltdown fails and the penalty applies.

Two distinct teams and two distinct sites are enforced by unique constraints. A team whose shield
absorbs the meltdown is excluded from the penalty, the payout pot, and site clearing; its shield is
spent at start.

---

## 3. Stack

### 3.1 Client — Flutter, two apps, three surfaces

Two Flutter apps in one repository: `app_player` (team, Android) and `app_staff` (volunteer and
admin, both web). They share no Dart code by design; the RPC surface in §5.3 plus the frozen JSON
shapes in `split.md` §4 are the only interface. This is what allows two developers to work in
parallel without touching the same files.

| Concern | Package | Note |
| --- | --- | --- |
| State | `flutter_bloc` | Cubits for simple screens, Blocs for riddle sessions and awards |
| Immutable state | `equatable`, `freezed` | Sealed state classes |
| Routing | `go_router` | Deep links; guards block navigation out of an open riddle |
| Backend SDK | `supabase_flutter` | Auth, RPC, Realtime |
| Local cache | `drift` (SQLite) | Snapshot cache + outbound queue |
| Map | `mapbox_maps_flutter` | Vector basemap, runtime GeoJSON layers |
| Geometry | PostGIS at seed time, GeoJSON to client | Client never computes zones |
| Positioning | `geolocator` | Accuracy and heading |
| AR fallback | `camera`, `sensors_plus`, `vector_math` | Bearing/tilt projection |
| QR generate | `qr_flutter` | Finish-task code on the team device |
| QR scan | `mobile_scanner` | Team scans meltdown site QRs; volunteer web scans the finish code, with manual code entry as fallback |
| 3D model | `model_viewer_plus` | Bundled `.glb`, no CDN |
| Notifications | `firebase_messaging` | FCM free tier |
| Audio/haptics | `audioplayers`, `flutter/services` | Sabotage alerts |

State architecture: every screen owns a `Bloc` or `Cubit`; shared repositories are provided with
`RepositoryProvider` at the app root. No service locator and no global mutable singletons. Each
feature folder holds `bloc/` (events, states), `view/`, and `widgets/`, and `bloc_test` covers the
session and scoring flows.

### 3.2 Backend — Supabase Free, one project

| Capability | Free limit | This project |
| --- | --- | --- |
| Postgres | 500 MB quota, 2 GB disk | well under; see §10.2 |
| PostGIS | available extension | zone polygons and points |
| Egress | 5 GB/mo | see §10.2 |
| Realtime sockets | 200 concurrent | 15 player devices + one per volunteer + admin |
| Realtime messages | 2M/mo, 100/s | state transitions only |
| Edge Functions | 500k invokes | push dispatch and archive |
| Auth MAU | 50k | teams + staff |
| Storage | 1 GB | unused; assets ship in the APK |
| Backups | none | hourly dumps during play |
| Idle pause | after 7 days | Worker keep-alive |

Two platform behaviours shape the design:

- **No email delivery is usable** (the built-in sender is capped at 2 messages/hour). There is no
  email flow at all: teams use anonymous sign-in plus a printed join code; staff accounts are
  admin-created with synthetic addresses and `email_confirm = true`.
- **The free tier restricts rather than bills.** Exceeding a quota degrades the project; it never
  produces an invoice. That property is the reason this vendor is acceptable under a $0 mandate.

### 3.3 Hosting, CI, distribution

| Need | Service | Free allowance |
| --- | --- | --- |
| Staff web | Cloudflare Pages | unlimited requests, 500 builds/mo |
| CI | GitHub Actions | unlimited for public repos, 2,000 min/mo private |
| APK distribution | GitHub Releases | unlimited |
| Keep-alive | Cloudflare Worker cron | 100k requests/day |
| Error reporting | Sentry free (optional) | 5k errors/mo |
| Domain | `*.pages.dev` | $0 |
| Basemap tiles | Mapbox | 25,000 MAU/month on the free tier |

### 3.4 Why this stack

- **The rules are constraints.** Lootbox first-claim, two-distinct-team meltdown resolution,
  one-award-per-task, one-open-session-per-team — each is a key or unique index, not application
  code that can race.
- **One free box does four jobs.** Postgres is the store, RLS is the authorization engine,
  `pg_cron` is the scheduler, and triggers are the realtime source.
- **One client language.** Team, volunteer, and admin surfaces are all Flutter. The two apps
  duplicate a thin core on purpose so neither developer edits the other's files.
- **Server-authoritative scoring.** Clients never write game state, so a modified APK cannot award
  points or shorten a timer.

---

## 4. System architecture

### 4.1 Context

```mermaid
flowchart LR
    Team["Team app<br/>Flutter Android"] -->|"RPC + Realtime"| SB["Supabase<br/>Postgres / Auth / Realtime"]
    Vol["Volunteer web<br/>Flutter Web"] -->|RPC| SB
    Admin["Admin console<br/>Flutter Web"] -->|RPC| SB
    SB -->|trigger| EF["Edge Function<br/>FCM dispatch"]
    EF -->|"HTTP v1"| FCM["Firebase Cloud Messaging"]
    FCM --> Team
    FCM --> Vol
    CRON["pg_cron<br/>phases, rotations, meltdowns"] --> SB
    KA["Cloudflare Worker<br/>keep-alive"] --> SB
    GH["GitHub Actions<br/>CI, releases, backups"] --> Pages["Cloudflare Pages<br/>admin web"]
    GH --> SB
    Team -->|"vector tiles"| MB["Mapbox"]
    Admin -->|"vector tiles"| MB
```

### 4.2 Containers

```mermaid
flowchart TB
    subgraph Player["app_player — Flutter Android"]
        PA["team surface"]
        PC["own rpc client, models, blocs, theme"]
        PA --- PC
    end

    subgraph Staff["app_staff — Flutter web"]
        VP["volunteer entrypoint"]
        AP["admin entrypoint"]
        SC["own rpc client, models, blocs, theme"]
        VP --- SC
        AP --- SC
    end

    subgraph Supabase["Supabase Free"]
        PG[("Postgres + PostGIS<br/>state and ledgers")]
        AUTH["Auth<br/>anonymous teams<br/>password staff"]
        RT["Realtime<br/>Broadcast topics"]
        FNS["Edge Functions<br/>push, archive"]
        CRON["pg_cron<br/>scheduler"]
        PG --> RT
        PG --> CRON
        PG --> FNS
    end

    PC -->|"REST RPC (PostgREST)"| PG
    SC -->|"REST RPC (PostgREST)"| PG
    PC -->|"WebSocket"| RT
    SC -->|"WebSocket"| RT
    PC -->|"session"| AUTH
    SC -->|"session"| AUTH
```

### 4.3 Connections

One socket per device, opened after auth, closed when the app backgrounds, reopened with
`rpc_event_snapshot(seq)` on resume. The count is `teams + volunteers + admin`, far inside the
platform allowance. There is no lease scheme and no poll fallback.

### 4.4 Realtime topics

| Topic | Subscribers | Payload | Cadence |
| --- | --- | --- | --- |
| `ev:{eventId}:public` | all clients | sabotage start/resolve, meltdown phase change, rush start, rotation | on change |
| `ev:{eventId}:team:{teamId}` | that team's device + its station volunteers | award, energy change, purchase, hint, penalty | on change |
| `ev:{eventId}:staff` | volunteers + admin | claim redeemed, claim voided, fix confirmed, passcode rotated | on change |

Rules:

- **Two topics per client.** After login the player subscribes to its team topic and the event
  public topic; either invalidation reloads the snapshot.
- **No ticks.** Countdowns derive from `expires_at` plus a client clock offset measured by
  `rpc_server_time()`. Only state transitions broadcast.
- **No presence for players.** Position is one row per team, written on the configured interval;
  it is never broadcast to other teams.
- **One message per mutation.** A failed meltdown is one broadcast with a penalty percentage;
  each team reads its own delta from the ledger.
- **Leaderboard is pull.** Visible screens refresh on a fixed interval.
- **Coalescing outbox.** Mutations write to `broadcast_outbox`; one trigger flushes per topic, so a
  bulk award cannot fan out per row.
- **Staff live map is pull.** `rpc_admin_positions(updated_since)`; no position fan-out.

### 4.5 Event phases

```mermaid
stateDiagram-v2
    [*] --> Lobby
    Lobby --> Live: admin start / starts_at
    Live --> Rush: rush window opens
    Rush --> Frozen: ends_at
    Frozen --> Published: admin publish
    Published --> [*]
    Live --> Paused: admin pause
    Paused --> Live
```

`events.phase` is authoritative and cached by clients. Every RPC validates it, so a tampered clock
cannot claim rewards after freeze. `pg_cron` advances phases; admin overrides are audited.

---

## 5. Data model

Points and energy are **append-only ledgers**. Cached totals exist only for read speed and are
maintained by trigger. Nothing executes `UPDATE teams SET points = ...`.

### 5.1 Entity relationships

```mermaid
erDiagram
    EVENTS ||--o{ ZONES : has
    EVENTS ||--o{ TEAMS : has
    EVENTS ||--o{ TASKS : has
    EVENTS ||--o{ LOOTBOXES : has
    EVENTS ||--o{ STAFF : has
    EVENTS ||--o{ STATIONS : has
    TEAMS ||--o{ RIDDLE_SESSIONS : opens
    TEAMS ||--o{ SCORE_LEDGER : earns
    TEAMS ||--o{ ENERGY_LEDGER : earns
    TEAMS ||--o{ CHECKINS : performs
    TEAMS ||--o{ LOOTBOX_CLAIMS : claims
    TEAMS ||--o{ TEAM_ITEMS : owns
    TASKS ||--o{ RIDDLE_SESSIONS : opened_as
    TASKS ||--o{ CHECKINS : awarded_by
    STATIONS ||--o{ STAFF : assigned_to
    RIDDLE_SESSIONS ||--o{ RIDDLE_INTERVALS : measures
    RIDDLE_SESSIONS ||--o{ FINISH_CLAIMS : finishes_as
    LOOTBOXES ||--o{ LOOTBOX_CLAIMS : claimed_by
    SABOTAGES ||--o| MELTDOWNS : escalates_to
    MELTDOWNS ||--o{ MELTDOWN_SITES : has
    MELTDOWNS ||--o{ MELTDOWN_FIXES : resolved_by
```

### 5.2 Tables

**Configuration and world**

| Table | Key columns | Notes |
| --- | --- | --- |
| `events` | `id, name, phase, starts_at, ends_at, timezone, campus_bbox, current_slot, staff_passcode_epoch` | one row per run or heat; `current_slot` drives slot resets; the static `event_passcode_hash` is no longer used; `staff_passcodes` owns the rotating codes |
| `staff_passcodes` | `staff_id, event_id, code, window_start, expires_at, epoch` | RLS-denied; current and previous windows kept for grace; codes unique per event |
| `game_config` | `event_id, key, value jsonb, version` | every tunable rule |
| `game_config_history` | `id, event_id, key, value, version, changed_at, changed_by` | every version, for dispute replay |
| `zones` | `event_id, q, r, label, geom geometry(Polygon,4326), center geography(Point,4326), neighbors int[], ring smallint, blackout_until` | GiST on `geom`; adjacency precomputed |
| `zone_blackouts` | `id, event_id, zone_ids int[], starts_at, ends_at, reason, rotation_index` | `reason ∈ rotation, sabotage`; one rotation row per `(event_id, rotation_index)` |
| `zone_visits` | `team_id, zone_id, first_visited_at` | PK `(team_id, zone_id)`; RLS default-deny; written by `rpc_report_positions` the first time a fix resolves into the zone |
| `tasks` | `id, event_id, zone_id, station_id, riddle_md, hint_md, base_points, lat, lng, arrival_radius_m, gate_id, hidden_until` | coordinates never exposed before arrival |
| `stations` | `id, event_id, name, lat, lng` | one per riddle in practice |

**Teams and identity**

| Table | Key columns | Notes |
| --- | --- | --- |
| `teams` | `id, event_id, name, auth_uid, login_name, login_email, color, points_cached, energy_cached, is_imposter, shield_until, shield_used_at, shield_used_sabotage_id, created_at` | credentials are admin-created; `login_email` is synthetic; the used shield is recorded against the sabotage that consumed it |
| `staff` | `id, auth_uid, role, station_id, display_name, active` | `role ∈ admin, volunteer` |

**Riddle sessions and scoring**

| Table | Key columns | Notes |
| --- | --- | --- |
| `riddle_sessions` | `id, event_id, team_id, task_id, state, entered_at, finished_at` | `state ∈ active, paused, finished, abandoned`; one **active** session per team, any number paused |
| `riddle_intervals` | `id, session_id, started_at, ended_at, closed_by` | elapsed is the sum of these; `closed_by ∈ passcode, finish` |
| `finish_claims` | `id, code unique, session_id, team_id, task_id, created_at, voided_at, redeemed_at, redeemed_by` | at most one live claim per session |
| `checkins` | `id, event_id, team_id, task_id, station_id, session_id, elapsed_seconds, quality, volunteer_points, base_awarded, time_mult, rush_mult, energy_awarded, created_at` | `unique(team_id, task_id)` |
| `score_ledger` | `id, team_id, delta, reason, ref_table, ref_id, created_at` | append-only truth |
| `energy_ledger` | `id, team_id, delta, reason, ref_id, created_at` | append-only truth |

**Play**

| Table | Key columns | Notes |
| --- | --- | --- |
| `task_reveals` | `team_id, task_id, revealed_at, gate_passed_at, source` | first riddle open; gate timestamp when a gate exists |
| `lootboxes` | `id, event_id, zone_id, lat, lng, tier, status, drop_table jsonb, gate_id` | `status ∈ dormant, available, looted` |
| `lootbox_claims` | `lootbox_id PK, team_id, claimed_at, reward_kind, reward_amount, idempotency_key` | PK enforces first-claim-wins; unique `(team_id, idempotency_key)` makes retries identical |
| `sabotages` | `id, event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at, resolved_at, meta` | `kind ∈ zone_lockout, reactor` |
| `meltdowns` | `id, sabotage_id, started_at, expires_at, state, penalty_pct, spared_team_ids` | `state ∈ active, resolved, failed`; spared teams are the shields consumed at start |
| `meltdown_sites` | `id, meltdown_id, label, lat, lng, qr_code unique, state, cleared_by_team_id, cleared_at` | two rows per meltdown |
| `meltdown_fixes` | `meltdown_id, team_id, site_id, confirmed_at` | `unique(meltdown_id, team_id)` and `unique(meltdown_id, site_id)` |
| `event_slot_archives` | `id, event_id, slot_no, created_at, created_by, starts_at, starting_energy, payload` | one JSON archive per reset slot; `unique(event_id, slot_no)`; RLS-denied, read through admin RPCs |
| `items` | `code, name, cost, purchase_limit, config jsonb` | catalog |
| `team_items` | `team_id, item_code, qty, used_at` | |
| `shop_purchases` | `id, team_id, item_code, cost, idempotency_key unique, payload jsonb` | replay-safe; the payload is the idempotent response |
| `item_uses` | `id, team_id, item_code, idempotency_key unique, payload jsonb, created_at` | replay-safe item consumption |
| `radar_scans` | `id, team_id, result jsonb, active, expires_at, created_at` | one active per team |
| `positions` | `team_id PK, lat, lng, accuracy_m, heading_deg, speed_mps, zone_q, zone_r, source, updated_at, seq` | latest only |

**Operational**

| Table | Purpose |
| --- | --- |
| `broadcast_outbox` | coalesced realtime events awaiting flush |
| `audit_log` | every staff mutation, override, void, phase change, and passcode pause |
| `push_tokens` | FCM registration per device |
| `rate_limits` | per-team and per-device counters |

### 5.3 RPC surface

All functions are `security definer` with `search_path = ''`. Every mutating RPC takes an
`idempotency_key` (ULID); a retry returns the original result instead of double-applying.

| RPC | Caller | Guarantees |
| --- | --- | --- |
| `rpc_server_time()` | any | authoritative `now()` for clock offset |
| `rpc_team_login_name(team_name)` | any | resolves a team handle to its synthetic login email; no password check |
| `rpc_team_me()` | team | returns the authenticated team's header, including its latest non-cancelled `sabotage`; `team_not_found` otherwise |
| `rpc_event_snapshot(seq)` | any | full/delta resync after reconnect; the team header includes its latest non-cancelled `sabotage` and the active `shield_used` marker. The meltdown is hidden for the imposter and spared teams. `seq` is `broadcast_outbox.id`; position rows always resync in full |
| `rpc_report_positions(jsonb[])` | team | batched, throttled, server zone resolve, arrival reveal |
| `rpc_zone_riddles(zone_id)` | team | riddle text only, no coordinates |
| `rpc_gate_passed(task_id, elapsed_s)` | team | records a cleared gate; required before opening a gated riddle |
| `rpc_open_riddle(task_id)` | team | opens a new session or resumes a paused one; starts an interval; refuses if another session is already active |
| `rpc_unlock_riddle(session_id, passcode)` | team device, passcode from staff | resolves the passcode to an active staff row; a volunteer code is rejected outside their station; audited; voids any live claim, closes the interval, pauses the session, unlocks the screen; rate-limited per team and staff |
| `rpc_exit_riddle(session_id, passcode)` | team device, passcode from any active volunteer/admin | the lost-team escape hatch: same pause/void/interval behavior as unlock but without the station check; audited as `riddle.exited`; rate-limited per team and staff |
| `rpc_staff_passcode()` | active staff | returns the caller's own personal rotating passcode, its expiry, server time, and interval; never exposed to a team |
| `rpc_staff_me()` | active staff | returns the caller's staff row, role, display name, and station; `not_staff` otherwise |
| `rpc_complete_task(session_id)` | team device, pressed by staff | voids any live claim, creates a new claim stamped with server time, returns the QR payload; the interval keeps running until redemption |
| `rpc_cancel_claim(claim_id)` | team | voids the claim so a dismissed QR cannot be redeemed; the interval keeps running |
| `rpc_redeem_claim(claim_id, quality, volunteer_points)` | volunteer | rejects a voided claim, computes elapsed up to `claim.created_at`, closes the interval, writes the score and task-energy ledgers, returns `energy_awarded`/`energy`; rejects a task in an active sabotage blackout unless the team is the imposter or shielded; idempotent |
| `rpc_claim_lookup(code)` | volunteer | returns team, task, elapsed, and claim state for a scanned QR |
| `rpc_leaderboard()` | any | masked standings plus the caller's own rank and score |
| `rpc_admin_void_award(checkin_id, reason)` | admin | reverses the score and energy ledger entries, audited |
| `rpc_open_lootbox(lootbox_id, idempotency_key)` | team | proximity, atomic claim, weighted roll |
| `rpc_use_imposter(kind, target_zone_ids)` | imposter team | time gate, single use; 1–3 zones or the reactor meltdown; broadcasts |
| `rpc_confirm_meltdown_fix(site_qr)` | team | fresh position, proximity, distinct non-imposter team and site; a spared team gets `meltdown_shielded` |
| `rpc_resolve_meltdown(meltdown_id, outcome)` | admin / cron | penalty/bounty or payout, audited |
| `tick_meltdowns()` | cron | advances 10/15/20/25 and fails at expiry |
| `rpc_radar_scan()` | team | energy debit, frozen snapshot |
| `rpc_purchase(item_code, idempotency_key)` | team | energy, purchase limit, ledger; replay-safe |
| `rpc_use_item(item_code, target, idempotency_key)` | team | shield / hint / radar use; a hint returns the clue; radar inserts an active 30 s scan and returns team positions; replay-safe |
| `rpc_admin_inject_sabotage(team_id, kind, zone_ids, reason)` | admin | injects a zone block, audited |
| `rpc_admin_cancel_sabotage(sabotage_id, reason)` | admin | cancels an active block, audited |
| `rpc_admin_revoke_imposter(team_id, reason)` | admin | removes a mis-granted imposter power; refuses while a sabotage is active; audited |
| `rpc_admin_correct_energy(team_id, delta, reason)` | admin | ledgered energy correction; audited and broadcast |
| `rpc_admin_*` mutations | admin | every mutating call audited |
| `rpc_admin_positions(event_id, updated_since)` | admin | latest team positions for the live map; pull |
| `rpc_admin_meltdown(event_id)` | admin | latest meltdown and both site QR codes for P-19 |
| `rpc_admin_rotate_passcode()` | admin | bumps the event epoch, rotating every staff code; audited |
| `rpc_admin_reset_slot(event, starts_at, starting_energy, confirm)` | admin | archives the current slot, clears play rows and lootbox claims, resets teams, re-spawns lootboxes, advances `current_slot`, and returns the event to lobby; audited |
| `rpc_admin_slot_archives(event)` / `rpc_admin_slot_archive(event, slot)` | admin | lists and returns per-slot archives for export |
| `rpc_admin_reset_team(team, starting_energy, confirm)` | admin | clears one team's play rows and claims, releases its lootboxes, resets its points/energy/flags; refuses while that team has an active sabotage; audited |
| `rpc_admin_staff_*` | admin | bulk volunteer/station management, audited |
| `rpc_admin_stations_*` | admin | station management, audited |
| `rpc_admin_audit(...)` / standings export | admin | audit and export; audit rows resolve the staff actor name, including the volunteer behind an exit code |

---

## 6. Game rules

### 6.1 Configuration

Every number lives in `game_config`; nothing is compiled in. Changes are versioned and snapshotted
into the event so a dispute can be replayed against the rules that were live.

### 6.2 Time decay

The riddle's elapsed time is the sum of its active intervals:

```
elapsed = Σ (interval.ended_at − interval.started_at), last interval ending at claim.created_at
mult    = clamp(1 - 0.10 × floor(elapsed / 5 min), 0.5, 1.0)
total   = round(base_points × mult × rush_mult) + volunteer_points
```

- Every interval boundary is a server timestamp. There is no local counter. Turning the device
  off or killing the app cannot close an interval, so it cannot shorten the clock.
- Only two things close an interval: a staff passcode (pause) or redemption of a claim (finish).
- The decay schedule (10% per 5 minutes, floor 50%) is the one in the specification.
- Because the value is computed once at redemption, a frozen leaderboard needs no repricing.
- Whether rush multiplies before or after the floor, and whether volunteer points decay, are open
  items in `PRD.md` §8.

### 6.3 Rotations and imposter lockout

The rotation runs every 20 minutes. Selection is deterministic from `event_id + rotation_index` so
every client agrees independently, weighted toward clusters with high task density.

| Property | Rotation | Imposter lockout |
| --- | --- | --- |
| Trigger | cron (`tick_rotations`) | imposter choice |
| Zones | 4–5 random demo zones | 1–3 |
| Duration | 3 demo minutes (open) | 5–10 min |
| Shield exemption | no | **yes** |
| Imposter exemption | no | **yes** |

Blocked zones refuse new awards, stop arrival reveals, and notify every team inside. Rotation blocks
enforce this with a check-in trigger (`zone_blocked`) and a task-reveal trigger (the insert is
skipped); the imposter and shield exemptions apply only to the imposter zone lockout.

The tick resolves an active zone block at `ends_at` and clears `teams.is_imposter`; a meltdown
resolution or failure clears the same marker in `resolve_meltdown`. An admin cancel also clears the
flag, so a team that wants the power again must be granted it again.

### 6.4 Reactor meltdown

```
penalty_pct = penalty_steps[min(floor(elapsed / 2 min), len - 1)]
penalty_steps = [10, 15, 20, 25]
```

- Clients derive the live countdown from `started_at` and `expires_at`; only transitions broadcast.
- **Failure:** every affected team loses `round(points_at_failure × pct)`; the actual sum is
  credited to the causing team. The `points_energy` scope also applies the energy share. The
  imposter and any team spared by a shield are outside both the penalty loop and the payout pot.
- **Success:** the projected payout is computed at the resolution instant, minted, and split
  between the clearing teams per the open split rule. A force-resolved meltdown pays the fixers
  that are present.
- Two sites and two distinct non-imposter teams, enforced by unique constraints. Imposters cannot
  clear a site.
- Site QRs are generated per meltdown (`TO5M|<uuid>`) and printed after start; static venue QR
  mapping is open. A photographed QR does nothing without a fresh position inside the radius.
- The tick locks the meltdown, computes the step once, updates the penalty, then fails at expiry.
  Transitions broadcast `meltdown.tick`/`site_cleared`/`resolved`/`failed` to every team.

### 6.5 Lootboxes

`spawn_lootboxes(event_id)` reads `game_config.lootbox_spawn_ratio` (one box per 2–3 zones, random
zones, every fifth rare), or the fixed `lootbox_spawns` fallback, and inserts idempotent `available`
rows. `rpc_open_lootbox(lootbox_id, idempotency_key)` locks the box,
checks phase, proximity, and the optional gate, then rolls a reward from the tier's server-side
weights:

```sql
insert into lootbox_claims (lootbox_id, team_id, ...)
values (...)
on conflict (lootbox_id) do nothing
returning lootbox_id;
```

No row returned means already looted; the RPC returns the holder and the client shows "Already
Looted". The primary key is the concurrency control; a unique `(team_id, idempotency_key)` makes a
retry return the original reward without a second ledger entry. Rewards are rolled server-side from
weights the client never sees. The imposter power does not enter the pool before the configured
unlock minute.

Drop probabilities are qualitative in the specification (energy high, points very low, imposter
power low); numeric weights and the claim radius are open items. The demo seed labels its values as
placeholders.

### 6.6 Leaderboard and Rush Fever

A `leaderboard` view ranks by `points_cached` and filters `phase <> 'lobby'`. During `rush` it
replaces the top three positions with rank bands while returning the viewer's own exact score.
Masking is server-side; the view never sends the hidden values.

Rush Fever (the final 30 minutes): task multiplier 1.5×, energy drops 2×, top 3 masked. Payouts
already committed are unaffected.

### 6.7 Location and radar

| | Map (always on) | Radar (paid, temporary) |
| --- | --- | --- |
| Sees | own position, zones, riddles, flags, lootboxes, blackouts | **every team's position** |
| Duration | continuous | a few seconds (value to be confirmed) |
| Source | local GPS + server zone resolve | frozen server snapshot |
| Cost | free | energy + cooldown (values to be confirmed) |

The map never shows another team. That is enforced in the data layer: a team can read only its own
`positions` row.

**Ingestion.** `rpc_report_positions(jsonb[])` accepts buffered fixes in batches, throttled to one
accepted fix per configured interval. The server resolves the zone with
`ST_Contains(geom, ST_MakePoint(lng, lat))`. Reveals are **never backdated**: after an offline
batch, only the newest fix can unlock a zone.

**Accuracy.** A fix below the configured accuracy threshold is still accepted for display but does
not trigger arrival or lootbox proximity. Spoofing is not modelled; scores come from volunteers.

**Radar.** One transaction: treat any `active` row whose `expires_at <= now()` as dead and clear
it, verify energy, cooldown, and no live scan, read all current positions, persist in
`radar_scans.result` with `expires_at`, and return. A partial unique index (`where active`)
enforces one live scan per team, so the expiry clear must happen in the same transaction. Frozen
at purchase, so re-opening the screen cannot buy fresher data for free.

---

## 7. Client architecture

### 7.1 Repository layout

Two Flutter apps, no shared Dart package. Each owns its `core`, `domain`, `data`, `features`, and
`ui`. Duplication is deliberate: it is what keeps the two workstreams file-disjoint.

```
app_player/                 # team surface, Android
  lib/
    main.dart
    core/                   # rpc client, clock sync, cache, queue, errors, tokens
    domain/                 # entities, value objects, scoring math (pure Dart)
    data/                   # repositories, drift DAOs, mappers
    features/
      auth/ map/ zones/ riddle/ session/ task/ gate/ lootbox/ ar/
      sabotage/ meltdown/ shop/ leaderboard/ settings/
    ui/                     # design tokens, primitives, layout
  assets/                   # glb models, sfx, seed copy
  test/

app_staff/                  # volunteer + admin surfaces, web
  lib/
    main_volunteer.dart
    main_admin.dart
    core/                   # rpc client, clock sync, session, errors
    domain/
    data/
    features/
      auth/ scan/ award/ passcode/ admin/ map/ staff/ audit/
    ui/
  test/
  web/
```

Layering inside each app is strict: `ui → features → domain ← data`. `domain` is pure Dart with no
Flutter or network imports, so scoring and elapsed-time math is unit-testable in milliseconds.

### 7.2 State and writes

Every feature exposes a `Bloc` or `Cubit`; widgets never call repositories directly.

```
UI event → Bloc → optimistic state → outbound queue (drift) → RPC → new state
```

Commands carry a device-generated ULID. On failure they stay queued with backoff and a visible
"pending" chip. Conflicts resolve to server truth with a specific message, never a generic error.

Five rules are enforced by the riddle feature, not by a generic guard:

- **Screen lock.** `go_router` guards plus `PopScope(canPop: false)` keep the team on the page. The
  back gesture opens the passcode sheet; any volunteer's passcode can exit the riddle, while the
  station volunteer can pause it. That closes the interval and pauses the session. The guard sits
  on the riddle route only, so the map route below it pops normally.
- **Map is a pushed child route.** The floating button at the bottom pushes the map over the riddle
  (`go_router` nested route). The riddle stays mounted, the session is untouched, and the clock
  keeps running while the map is open.
- **The clock is derived, never stored.** A one-second tick sums the closed intervals plus the open
  one, using the measured clock offset. Nothing decrements, so a backgrounded app or a wrong
  system clock cannot change the result.
- **Paused riddles stay in the list.** Any number of sessions may be paused; only one can be
  active, so opening another riddle requires leaving the current one first.
- **Cancel on back.** Leaving the QR page calls `rpc_cancel_claim`, which voids the claim and
  returns to the locked riddle. The interval keeps running, so a premature QR gains nothing.

### 7.3 Offline behaviour

| Data | Strategy |
| --- | --- |
| Riddle text, task copy, style, fonts | cached in `drift` / bundled |
| Zones, flags, team state | cached; painted on cold start |
| Basemap | **network required**; Mapbox manages its own tile cache |
| Leaderboard | cached with `fetched_at`; stale badge |
| Sabotage / meltdown | cached; countdown recomputed from `expires_at` |
| Open session | server-owned; the client renders the timer from server timestamps |

`rpc_event_snapshot(seq)` replaces the cache atomically after a reconnect, so a silently stale
state cannot survive one. `CachingSnapshotRepository` also keeps the last snapshot in memory:
shop, map, and leaderboard paint that copy immediately and refresh in the background. The map uses
it for the first frame, then replaces fog, positions, and markers when the fresh snapshot arrives.

### 7.4 Map rendering

`mapbox_maps_flutter` with Mapbox Standard (`lightPreset: night`) and a public access token supplied
at build time. Zones, arrived-task pins, flags, radar markers, and the position puck are runtime
GeoJSON sources and layers on top of the basemap.

| Layer | Type | Notes |
| --- | --- | --- |
| Basemap | Mapbox vector tiles | roads, buildings, green space |
| Zones | GeoJSON fill + line + stripe pattern | explored normal/revealed/unread/blacked out; unexplored cloudy overlay; blacked-out zones get red diagonal stripes and a red edge even through fog; selected zones get an opaque dark-grey fill and a white edge; no zone numbers or labels |
| Arrived tasks | symbol | exact pin only after server-confirmed arrival |
| Flags | symbol + circle | flag at the exact completed-task point; the zone stays normal |
| Radar | symbol + circle | source stays mounted; data is empty outside the 30 s scan |
| Own position | circle + accuracy ring | high-contrast amber puck with white halo/dark stroke; ring from `accuracy_m` |

Radar markers live in a separate GeoJSON source that stays mounted with empty data outside a scan.
The shop passes the captured teams and server expiry as the `/map` route extra; the map clears the
source at `expires_at`, so no code path can leave another team on screen. Mapbox attribution and
logo stay visible; the token is rotated after the event and usage is monitored (§9.5).

The map reads the app-scoped `LocationService` (`fixes` stream and `latest` fix); it never opens its
own GPS stream. `snapshot.zones[].geom` supplies the zone GeoJSON, and
`snapshot.blackouts`/`meltdown`/`lootboxes` supply the dynamic layers.

Zones carry an `explored` flag from `zone_visits`. Unexplored zones get a cloudy fill, no label, and
no riddle hint; the normal map does not react to zone taps. The `/map?mode=zone_pick` route still
shows all zones and consumes taps for selection. `rpc_report_positions` writes the visit the first
time a fix resolves into a zone, so a fogged zone clears after the team physically enters it.

**Map foundation (1B.1/1B.2).** `mapbox_maps_flutter` **3.36.1** is pinned in `app_player`. The
public token comes from `--dart-define=MAPBOX_ACCESS_TOKEN`; an empty token shows the placeholder and
never constructs the platform map. The surface uses sources `to5-zones`, `to5-self`,
`to5-self-accuracy`, `to5-tasks`, `to5-lootboxes`, and `to5-radar`; the fill/line/symbol layers
derive the zone visual and labels, the accuracy ring is a 64-vertex meter polygon, the position puck
is a circle from the shared fix, and the radar layer draws a colored circle plus team name from the
shop's route extra until expiry. The screen/cubit and GeoJSON model are tested through an injected
`MapSurface` fake; the real basemap/tiles and the two-client blackout propagation need a manual
token/device check.

### 7.5 Map state machine

```
normal ──(meltdown active)──▶ meltdown ──(both green | timeout)──▶ normal
```

- The mode derives from server state (`meltdowns.state`), never a local flag, so reconnects and
  cold starts land correctly.
- In `meltdown`, normal sources are **detached**, not dimmed: zones, riddles, flags, lootboxes,
  radar, and imposter cues all disappear. Only the basemap, own position, and two red sites remain.
- Site markers carry their own state (`red` → `green`) so both teams see progress.
- Exiting restores layers without a flicker.
- Rush and blackouts are layer modifiers, not modes; only meltdown clears the map.

### 7.6 Location acquisition

`geolocator` uses the fused provider and falls back to the platform provider when Play Services is
absent. Sampling is adaptive: high accuracy with a distance filter while the map is open, medium
accuracy on other screens, stopped in the background, and a forced fresh fix before a lootbox or
AR unlock. The concrete intervals and the accuracy threshold are open items in `PRD.md` §8.

Fixes go to a bounded queue and flush in batches; a pending batch also flushes on a short timer so
fog clears while walking instead of waiting for a full batch. The same queue draws the local "my
track" polyline. A poor fix is shown as an uncertainty circle and the AR view is offered instead of
asserting a wrong position.

### 7.7 AR fallback

The requirement is visual confirmation when GPS drifts, not ARCore. Baseline:

1. Camera preview with heading from magnetometer/accelerometer fusion.
2. Target bearing and distance from the last trusted fix.
3. The `.glb` model is projected into the preview offset by `(bearing − heading)` and pitch, so it
   drifts as the player turns.
4. Scanning succeeds only when the reticle overlaps the model **and** a fresh fix exists inside the
   claim radius.

An `ArView` interface leaves room for an ARCore tier behind a flag, with no rewrite.

### 7.8 Digital gates

A `Gate` contract: `generate(seed)`, `validate(input)`, `difficulty`. Seeds derive from the task id
so puzzles match across a team's device. Gates are client-side; the server records
`gate_passed_at` and elapsed time through `rpc_gate_passed`. `tasks.gate_id` is nullable, and null
means direct unlock. `rpc_open_riddle` refuses a gated task until its gate timestamp exists.

Gate code and the three mini-games are owned by Dev B (see `split.md`); the riddle session that
requires them is owned by Dev A. The interface is the gate record, not a shared widget.

---

## 8. Staff surfaces

| Surface | Build | Why |
| --- | --- | --- |
| Volunteer | Flutter Web | no install; works on a phone browser or a laptop; QR scan or typed claim code |
| Admin | Flutter Web on Pages | large-screen map, bulk staff management, live ops |

Both surfaces share one web app and one auth gate. The role is seeded in
`app_metadata.role`; the app loads the active staff row and station through
`rpc_staff_me` and routes on the staff row's role. Every RPC enforces the role
again.

| Capability | Volunteer | Admin |
| --- | --- | --- |
| Sign in with email + password | yes | yes |
| See own rotating staff passcode | yes | yes |
| Scan or type a claim and score | own station's task | any station |
| Pause a riddle with own passcode | own station | any station |
| Exit a riddle with any volunteer passcode | any station | any station |
| Create/assign/deactivate volunteers | no | yes |
| Phase control, live map, imposter, sabotage, meltdown | no | yes |
| Point corrections, award voids, audit, export | no | yes |

**Volunteer flow:** sign in → the app resolves the role → the volunteer home shows the volunteer's
own passcode with its expiry and the station's task → scan the team's finish QR with the browser
camera, or type the claim code shown under it → the app shows team, task, and elapsed → enter
quality and performance points (the screen shows the computed total) → confirm → the leaderboard
updates. To pause a riddle, the volunteer types their own passcode on the team's device; the
volunteer app does not call a pause RPC itself. The code is rejected at another station.

Volunteers cannot score without a claim. A team whose device cannot produce one does not get
scored — the volunteer has no override, by design. The passcode pauses a riddle and voids a live
claim; it does not finish or score the task.

**Admin flow:** the admin dashboard is the only full-control surface: phase control, live map of
team positions, team registration/password reset, volunteer creation/assignment/deactivation,
imposter grant, sabotage injection/cancellation, meltdown force-resolve, point corrections, award
voids, own-passcode view/force-rotate, audit log, and final standings export.

**Staffing model:** each station holds one task and is staffed by several volunteers. A volunteer
belongs to exactly one station (`staff.station_id`); a station can have many volunteers. No
many-to-many table is needed. The database invariant `staff_volunteer_station_required` rejects a
volunteer with no station, and `rpc_staff_me` refuses one. The station assignment is the task
assignment: if a station ever holds several tasks, a volunteer would score all of them unless a
task-level assignment is added. `rpc_claim_lookup` and `rpc_redeem_claim` already reject a task
outside the volunteer's station.

**Provisioning:** volunteer accounts are email/password accounts bound to a station. The admin
creates or bulk-creates them, assigns a station, resets a password, and deactivates a volunteer to
revoke their code. `create_volunteer` and `reset_volunteer_password` return a one-time password for
the admin to hand over. This runs through an `admin-staff` Edge Function that verifies the caller's
admin JWT before using `service_role`, alongside `admin-teams`. Dev B owns it; both developers
approved the split. A volunteer's login password is static and personal; the rotating passcode is
short-lived and personal.

### 8.1 Per-volunteer rotating passcode

- Each active staff member has a **personal** code. A volunteer's code is accepted only for a task
  at the volunteer's station; an admin's code is accepted at any station. Codes are never sent to a
  team in the snapshot.
- The server is the only source. Codes live in the RLS-denied `staff_passcodes` table, keyed by
  staff and window; `events.staff_passcode_epoch` invalidates every code on an admin force-rotate.
  `rpc_staff_passcode()` returns the caller's own
  `{ code, expires_at, server_time, interval_seconds }` to an active staff row. The app renders a
  server-synced countdown; the device clock is not trusted.
- The event config keys are `staff_passcode_interval_s` (300), `staff_passcode_digits`,
  `staff_passcode_grace_s`, and `staff_passcode_attempts_per_minute`; an event missing any key fails
  with `passcode_not_configured`. The demo seed sets 300/6/30/10 as placeholders.
- `rpc_staff_passcode()` resolves the event from the volunteer's station; for an admin it uses the
  latest lobby/live/rush/paused event. For heats or multiple live events, add an event parameter or
  `staff.event_id`.
- `rpc_unlock_riddle(session_id, passcode)` resolves the code to an active staff row, rejects a
  volunteer code whose station does not match the task, accepts the current window plus a short
  grace after a rotation, rate-limits per team and per staff member, voids any live claim, closes
  the interval, pauses the session, and writes `audit_log` (`riddle.paused`) with the staff actor,
  team, task, and station. Passcode failures return
  `{error: "invalid_passcode" | "station_mismatch" | "rate_limited"}` instead of raising so the
  attempt counter commits; `not_authenticated`, `session_not_active`, and `passcode_not_configured`
  still raise. The interval is 5 minutes; grace, format, and the attempt limit are open in
  `PRD.md` §8.
- `rpc_exit_riddle(session_id, passcode)` is the lost-team escape hatch. It resolves the code the
  same way but deliberately skips the station check, so any active volunteer (or admin) can pause
  the session and let the team try another riddle. It voids a live claim, closes the interval,
  writes `audit_log` (`riddle.exited`) with the code owner's station and the task station, and
  broadcasts `session.paused` with `reason: "exit"`. Wrong codes return `invalid_passcode`; the
  rate limits are shared with `rpc_unlock_riddle`.
- Rotation uses a common time window; each staff code is distinct. Codes are stored per staff in
  `staff_passcodes` with the window and expiry; `rpc_staff_passcode`, `rpc_unlock_riddle`, and
  `rpc_exit_riddle` read the same row. The generator retries until the code is unique among active staff for the event; a
  collision is a bug, not a random pick. The `taskops-rotate-passcodes` pg_cron job runs every
  minute for live/rush events and broadcasts the new window.
- `rpc_admin_rotate_passcode()` bumps the event epoch and forces the next window for every staff
  member. It returns `{event_id, rotated_at, epoch, interval_seconds}`, audits
  `admin.rotate_passcode`, and broadcasts `passcode.rotated` on the staff topic; clients refetch
  rather than waiting for a local countdown.
- Only the owner sees their code. An admin cannot read another volunteer's code; deactivating the
  volunteer (`staff.active = false`) revokes it immediately.
- The staff app loads `rpc_staff_me` after sign-in and on restore. A `not_staff` response signs the
  app out, so a deactivated staff row does not keep the shell open. External sign-outs from the
  Supabase auth stream also return the app to `/login`.
- If the staff RPC fails, the app shows "passcode unavailable" rather than a possibly expired code.

**Limits:** per-volunteer attribution and station scoping make a shared code traceable, but a team
that sees a volunteer's code can still use it until the next rotation; the audit names the
volunteer. Rotation and rate limiting are the mitigations. A hard control still requires a
staff-authenticated pause RPC instead of a code typed on the team's device; that is not the chosen
design. Residual risk is tracked as PI-17.

---

## 9. Security and fairness

### 9.1 Trust boundaries

The publishable key is public by design (legacy anon keys behave the same). Therefore:

- **RLS on every table, default deny.** Clients may read public map data and their own team's rows.
  No client has insert or update on any game table.
- All mutations go through `security definer` RPCs that re-check phase, identity, scope, rate, and
  proximity.
- `search_path = ''` everywhere; no dynamic SQL from client input.
- Staff role comes from `app_metadata`, which users cannot edit; the active staff row is
  authoritative and the app loads it through `rpc_staff_me`. Station scope is a join on
  `staff.station_id`, checked inside the RPC; the `staff_volunteer_station_required` check keeps a
  volunteer's station non-null.

### 9.2 Identity without email

| Role | Credential | Provisioning |
| --- | --- | --- |
| Team | team name + password, admin-created | admin registers the team; one device per team is enforced at distribution |
| Volunteer | email + password; personal rotating passcode shown after login | admin creates/assigns `vol<n>@taskops.example`, `email_confirm = true`, no mail sent; station-bound |
| Admin | email + password; TOTP is not implemented yet | created at setup |

Self-signup, email change, and recovery are disabled. A team password is reset by an admin. Account
creation and password reset run through an Edge Function that verifies the caller's admin JWT before
using the `service_role` key.

### 9.3 Riddle sessions and finish claims

- `rpc_open_riddle` starts a session and its first interval. Re-entering a paused session starts a
  new interval and resumes the clock. A second session cannot be started while one is active.
- Elapsed is **derived**: the sum of closed intervals plus the open one, recomputed every second
  from the measured clock offset. It is never a stored countdown, so turning the device off,
  killing the app, or changing the system clock does nothing.
- `rpc_unlock_riddle(session_id, passcode)` resolves the code to an active staff row, rejects a
  volunteer code whose station does not match the task, accepts the current window with a short
  grace after a rotation, rate-limits per team and per staff member, voids any live claim, closes
  the interval, pauses the session, and unlocks the screen. Staff use it when a station is crowded
  so the team can leave and attempt another riddle; the paused riddle does not decay while it is
  paused. The pause is audited against the staff member.
- `rpc_exit_riddle(session_id, passcode)` takes the same pause path but skips the station check, so
  any active volunteer can let a team that cannot reach the station volunteer leave and try another
  riddle. It is audited as `riddle.exited`; the session remains resumable with its original clock.
- `rpc_staff_passcode()` returns the caller's own code and its expiry to an active staff row. The
  player snapshot never includes it.
- `rpc_complete_task(session_id)` voids any live claim and creates a new one stamped with
  `created_at = now()`. It returns the QR payload
  `TO5|<claim_id>|<team>|<task>|<elapsed>`. There is no signature: the claim id is the authority,
  and the other fields exist for the volunteer to read.
- `rpc_cancel_claim(claim_id)` voids the claim when the QR page is dismissed. A dismissed QR is
  dead; a screenshot of it is useless. The interval keeps running, so nothing is gained by tapping
  early.
- `rpc_redeem_claim` ignores the printed elapsed, computes elapsed up to `claim.created_at`, closes
  the open interval at that timestamp, and writes the ledger. A team cannot shorten its own time by
  editing the QR.
- Claims are single-use and bound to team and task. A second volunteer scanning the same QR gets
  the existing result, not a second award. Redeeming a voided claim is refused.
- Because a claim is only a timestamp carrier, the protection against a premature "complete task"
  is the volunteer: they see the QR, they run the task, they enter the points. Cancelling on back
  means a team that taps early gains nothing but a fresh timestamp.

### 9.4 Fairness controls

| Threat | Control |
| --- | --- |
| Device off or app killed to stop the timer | intervals open and close only on server calls; the device clock is never used |
| Edited QR time | server computes elapsed from `claim.created_at` and the interval table |
| Premature "complete task" | back voids the claim; the volunteer generates a new one and enters points |
| Replayed claim | single-use claim id, voided claims refused, idempotent redemption |
| Score tampering | no client writes; ledger only; server clock |
| Double award | ULID idempotency + `unique(team_id, task_id)` |
| Lootbox race | primary key on `lootbox_id` |
| Meltdown collusion | unique team and unique site constraints |
| Passcode guessing | per-staff rotating code, per-team and per-staff rate limiting, short-lived window |
| Passcode shoulder-surfing | per-volunteer attribution, station scoping, and short rotation; residual risk accepted as PI-17 |
| Passcode attribution | the code resolves to the staff row; every pause is audited |
| Passcode rotation race | accept the current window with a short grace; show a server-synced expiry |

### 9.5 Backups, tokens, keep-alive

- Hourly during play: `scripts/backup.sh data` dumps the play tables; the 00:00 UTC run is
  `scripts/backup.sh full`. `.github/workflows/backup.yml` uploads encrypted artifacts while the
  `BACKUP_ENABLED` repository variable is true.
- `scripts/restore-drill.sh` restores a full dump into a blank scratch database and verifies the
  counts; run it before the event and after schema changes. Setup and commands are in
  `docs/BACKUP.md`.
- After the event: `rpc_admin_archive_event(event_id, event_name)` stores the event, standings,
  ledgers, and play rows as JSON in `event_archives`, then deletes the play rows. The event, teams,
  tasks, zones, stations, staff, config, and audit log remain. `rpc_admin_event_archive(event_id)`
  returns the stored snapshot for export.
- Between slots: `rpc_admin_reset_slot` stores the current slot in `event_slot_archives`, clears
  sessions/claims/check-ins/ledgers/items/positions/visits/reveals/sabotage/blackouts, re-spawns the
  lootboxes (random ratio or fixed fallback), resets teams to 0 points and the chosen starting
  energy, advances `events.current_slot`, and returns the event to lobby with the new `starts_at`.
  The event duration is preserved. Slot archives are read with `rpc_admin_slot_archives` and
  `rpc_admin_slot_archive`.
- One team can be reset alone with `rpc_admin_reset_team`; its login/name stay, its play rows and
  claims clear, and any boxes it claimed return to `available`. An active sabotage blocks the reset.
- **Mapbox token:** public tokens cannot be URL-restricted for mobile, so the token is rotated
  immediately after the event, and account usage is checked during it. A leaked token is the main
  cost risk in the stack.
- A Cloudflare Worker pings `/rest/v1/` every few hours to prevent the idle pause; GitHub Actions
  runs a weekly check. The admin console shows the last successful ping.

---

## 10. Operations

### 10.1 CI/CD

```
.github/workflows/
  app-ci.yml        # analyze, test, build APK, build web
  db-ci.yml         # supabase start, migrations, pgTAP: RLS, sessions, scoring
  release.yml       # tag → player APK + staff web deploy
  backup.yml        # hourly dumps during the event window
  keepalive.yml     # weekly health
```

PR → analyze, unit tests, RLS and session tests. Merge → admin web deploys, APK uploaded to a
rolling prerelease. Tag → versioned APK in GitHub Releases plus a printed QR poster.

Signing: one keystore, stored encrypted in the repo and offline with the organiser. Losing it
forces every phone to uninstall and reinstall.

### 10.2 Capacity

Exact volumes depend on two values that are not confirmed (the position interval and the number of
riddles), so only the formulas are fixed:

| Flow | Volume |
| --- | --- |
| Position upserts | `teams × accepted fixes per run` |
| Riddle sessions | `≤ teams × riddles` |
| Check-ins | `≤ teams × riddles` |
| Public broadcasts | `state changes × connected devices` |
| Peak sockets | `teams + volunteers + 1` |

For scale: the platform allows 200 concurrent sockets and 2M messages per month, and the database
quota is 500 MB. Even with three volunteers per riddle, no line approaches those limits, so the
remaining risk is operational rather than volumetric.

### 10.3 Cost

| Item | Cost | Ceiling |
| --- | --- | --- |
| Supabase Free | $0 | restricts, never bills |
| Mapbox | $0 inside the free tier | 25,000 MAU/month |
| Cloudflare Pages | $0 | 500 builds/mo |
| Cloudflare Worker cron | $0 | 100k req/day |
| GitHub Actions | $0 | 2,000 min/mo private, unlimited public |
| GitHub Releases | $0 | — |
| FCM | $0 | unlimited |
| **Total** | **$0** | |

The one way to break $0 is Mapbox usage or a leaked token; see §9.5.

### 10.4 Risks

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Mapbox token extracted from the APK | Med | High | rotate after the event, monitor usage, alert thresholds |
| Project paused before the event | Med | High | Worker + Actions keep-alive, unpause drill |
| Cellular dead spot | Low | Med | read cache + write queue; volunteers as relays |
| GPS drift indoors | High | Low | AR fallback, arrival confirmation, volunteer judgement |
| Volunteer double-awards | Med | High | idempotency + `unique(team_id, task_id)` |
| Volunteer picks the wrong team | Med | Med | team and task shown on scan; admin void |
| Team keeps a riddle open for hours | Med | Med | session stays open, decay punishes, admin can abandon |
| Phone battery | Low | Low | devices are charged and checked before the event |
| Single-region outage | Low | High | accepted at $0; paper scores at stations |

---

## 11. Build order

| Phase | Deliverable | Exit criterion |
| --- | --- | --- |
| **P0** | Repo, CI, auth/join, PostGIS zones, Mapbox + layers, position ingestion, admin skeleton | Two phones track themselves; zone resolve matches the polygon on screen; tiles load with the token |
| **P1a** | Map complete: zones, self marker, proximity reveal, flags, rotation, riddle text | Entering a zone unlocks the right riddles |
| **P1b** | Riddle sessions: lock screen, staff passcode, interval clock, finish QR, volunteer redemption, decay, ledgers, leaderboard | Clock survives force-close; a dismissed QR is refused; edited time is ignored; retry does not double-award |
| **P1c** | Sabotage: imposter grant, zone lockout with shield exemption, meltdown with sites and map state, FCM alerts | Two teams clear two sites; a lockout blocks scoring but not a shielded team |
| **P1 exit** | Playable event: teams, volunteers, admin | A full dry run produces a defensible leaderboard |
| **P2a** | Lootboxes: spawn, proximity claim, race, already-looted | concurrent claims → one winner |
| **P2b** | Economy: energy, shop, shield, radar, hints | energy spent once per purchase; radar shows all teams then vanishes |
| **P2c** | Rush Fever: mask, 1.5×, 2× energy, phase transitions | rush state reaches every client |
| **P3** | Gate engine and three mini-games on selected riddles | gated riddle unreadable until passed |
| **P4** | Pseudo-AR camera and scan | AR succeeds only with a fresh fix inside the radius |
| **P5** | Hardening: load run, network-drop drill, rehearsals, restore test | budgets sane; reconnect without duplicate awards; restore succeeds |

Dependencies and trims:

- P1 is three phases because sabotage needs a score to take percentages of.
- P2c is split out so Rush can be cut without touching lootboxes.
- P3 and P4 touch nothing earlier: `gate_id` is nullable and AR only re-confirms a GPS claim.
- If time runs short, cut **sabotage → rotation → lootbox tier variety**. Never cut scoring.

---

## 12. Appendix

### 12.1 Zone polygons

Zones are polygons. The demo seed builds a hex grid over the event's campus bbox and clips it to the
event owner's play-area outline with `generate_zone_grid_polygon(event_id, boundary, 80)`: every
PostGIS `ST_HexagonGrid` cell that touches the boundary is clipped to it and stored in 4326. Labels
come from the full campus-bbox grid, so a clipped cell keeps its `Z11`, `Z68`, … name instead of
being renumbered. No zone geometry extends outside the boundary. The 80 m cell edge is a placeholder.
The older `generate_zone_grid(event_id, lat, lng, cell_m, radius_cells)` still builds a center/radius
grid for tests and fallback.

```sql
-- zone for a fix
select id from zones where ST_Contains(geom, ST_SetSRID(ST_MakePoint(lng, lat), 4326));
```

Hex cells tile and share only edges, so `ST_Contains` resolves interiors unambiguously; any
authored polygons must not overlap. `neighbors` is a curated reveal graph, not `ST_Touches`.
`ST_DWithin(center, point, meters)` still handles proximity checks.

### 12.2 Repository layout

```
taskops/
  docs/
    PRD.md                  # product spec and numbers
    Rules.md                # working rules
    ARCHITECTURE.md         # this file
    Phases.md               # plan
    Memory.md               # progress log
    POTENTIAL_ISSUES.md     # risks
    task_ops_5_draft_1_specification.md   # historical input
  app_player/              # team app; A: shell, riddle, sabotage, scoring; B: map, lootbox, radar, gates
  app_staff/               # volunteer + admin app (Dev B)
  supabase/                # schema, RPCs, seeds, pgTAP (Dev B)
    migrations/
    functions/fcm-push/
    seed/
    tests/
  .github/workflows/
    player.yml             # Dev A
    staff.yml              # Dev B
    db.yml                 # Dev B
  tools/
    zone_polygons.sql        # optional authored polygon import → SQL seed
    seed_riddles.py         # riddle text → tasks + stations
    qr_apk.py               # prints the release QR poster
    mapbox_style.md         # style ids and token rotation runbook
  split.md                  # temporary parallel-work plan
```

---

## 13. Configuration keys

**Values are owned by `PRD.md`.** §6 of the PRD holds the confirmed numbers; §8 holds the open
ones. The seed config below mirrors the confirmed values and leaves every undecided key `null` on
purpose. A `null` must be filled at seed time or the RPC refuses to run; it is never defaulted in
code.

```jsonc
{
  "decay":     { "step_pct": 10, "step_minutes": 5, "floor": 0.5 },
  "rush":      { "window_minutes": 30, "task_multiplier": 1.5, "energy_multiplier": 2.0, "mask_top_n": 3 },
  "lootbox":   { "claim_radius_m": null, "weights": null },
  "imposter":  { "unlock_minute": 20, "single_use": true },
  "tasks":     { "arrival_radius_m": null, "reveal_radius_zones": null },
  "lockout":   { "rotation_minutes": 20, "rotation_zones": null, "rotation_duration_minutes": null,
                 "sabotage_zones_max": 3, "sabotage_minutes": { "min": 5, "max": 10 } },
  "reactor":   { "countdown_minutes": 8, "sites": 2, "site_radius_m": null,
                 "fix_teams_required": 2, "penalty_steps": [10, 15, 20, 25],
                 "step_minutes": 2, "resolver_share": null },
  "shop":      { "shield_cost": null, "radar_cost": null, "hint_cost": null,
                 "shield_sabotage_immunity": true, "shield_meltdown_immunity": null },
  "radar":     { "duration_seconds": null, "cooldown_seconds": null,
                 "scope": "all", "show_identity": null },
  "positions": { "min_seconds": null, "max_accuracy_m": null },
  "limits":    { "max_teams": 15 }
}
```

Every change to a rule is an `UPDATE game_config` with a version bump, snapshotted into the event so
a dispute can be replayed against the rules that were live.
