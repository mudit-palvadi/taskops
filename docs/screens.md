# Task Ops 5 — Screen inventory

**Scope:** the participant Android app (`app_player`) on the PR 50 `ui/design-system` branch.
**Source:** `541994f` (`feat(player): add nav shell and mission flow screens`), based on `main` at
`c571f84`.
**Surface:** dark-only “Mission Console” UI. The staff web app (`app_staff`) is a separate surface;
its screens are listed in the appendix.

---

## 1. App shell and navigation

### Global frame

- `MaterialApp.router` with a fixed dark theme and `StarfieldBackground` behind every route.
- No light theme and no seed-derived colours: every Material 3 slot is pinned by `OpsColors`.
- `AuthGate` decides between **Login** and the authenticated **Home** shell.
- `MissingConfigApp` replaces the app when Supabase build defines are absent.

### Bottom navigation (`ConsoleNavBar`)

Four persistent destinations, shown only on screens where they make sense:

| Item | Route | Shown on |
| --- | --- | --- |
| HOME | `/` | Home during live/rush/paused, Shop, Leaderboard |
| MAP | `/map` | Home during live/rush/paused, Shop, Leaderboard; Map normal mode |
| SHOP | `/shop` | Home during live/rush/paused, Map normal mode, Leaderboard |
| RANKS | `/leaderboard` | Home during live/rush/paused, Map normal mode, Shop |

The bar is **not** shown on Login, permissions, riddle, gate, sabotage, settings, the lobby/ended
home states, the map picker, or meltdown mode. Settings is reached from the home app-bar gear.

### Routes

| Route | Screen |
| --- | --- |
| `/` | Auth gate → Login or Home |
| `/map` | Map (normal mode) |
| `/map?mode=zone_pick&max=3` | Map in zone-picker mode |
| `/leaderboard` | Leaderboard |
| `/shop` | Shop |
| `/settings` | Settings |
| `/gate` | Security gate mini-game (requires `GateArgs` extra) |
| `/sabotage` | Imposter sabotage |
| `/riddle/:taskId` | Riddle session |

Sheets and dialogs are not routes: zone sheet, passcode, hint, radar, lootbox, meltdown site,
sabotage confirmation, meltdown alert, shield-used alert, purchase confirmation.

### Flow

```mermaid
flowchart TD
  boot[Bootstrap / restoring] --> login[Login]
  login --> perm{Location granted?}
  perm -- no --> permissions[Location permission]
  perm -- yes --> home[Home / Mission Log]
  home --> map[Map] --> lootbox[Lootbox sheet]
  map --> radar[Radar sheet / overlay]
  map --> meltdown[Meltdown mode] --> site[Site sheet]
  map --> picker[Zone picker]
  home --> shop[Shop] --> purchase[Purchase sheet]
  home --> ranks[Leaderboard]
  home --> settings[Settings]
  home --> zone[Zone sheet] --> riddle[Riddle]
  home --> sabotage[Sabotage] --> confirm[Confirm sheet]
  riddle --> gate[Gate]
  lootbox --> gate
  sabotage --> picker
```

---

## 2. Design-system primitives

| Token / component | What it is |
| --- | --- |
| `OpsColors` | Space `#0B0D17`, panel `#171B2E`, raised `#1F2540`; brand cyan, yellow, purple, red, lime, blue, pink, orange, gold; dim variants for panels; text/muted/red-text; bevel/outline/shadow; disabled |
| `OpsRadii` | Panel 24, button 16, pill 999, outline 3, bevel 2, pressed travel 3 |
| `OpsShadows` | Hard, blur-free console shadows and a pressed variant |
| `OpsType` | Fredoka display face (large/headline/title/label) and SpaceMono for timers and codes; timer is yellow |
| `ConsolePanel` | Beveled panel with accent strip, border, hard shadow; optional tap |
| `ArcadeButton` | Press-travel wrapper used around primary actions |
| `SectionHeader` | Uppercase section title with optional trailing action |
| `TeamHeader` | Avatar, team name, `YOU` / `IMPOSTER` pills, stat chips |
| `StatChip` / `TopStatChips` | Compact points/energy values; richer body chip carries units |
| `StatusPill` | Cleared, gate, shield, imposter, you, neutral variants |
| `SpriteAsset` | PNG sprite loader with fallback icon |
| `AstronautAvatar` / `CrewmateAvatar` | Team-coloured player avatars |
| `Podium` | Static top-three podium for the event-end home body |
| `ConsoleNavBar` | Four-destination bottom shell |
| `StarfieldBackground` | Global animated space background |
| Sprites / fonts | `marker_flag.png`, `marker_crate.png`, `marker_supply.png`; Fredoka variable, SpaceMono bold |

---

## 3. Player screens

### P-01 — Splash / bootstrap

- **Where:** `AuthGate`, while the session is restoring.
- **Contains:** centred progress indicator over the starfield.
- **States:** restoring → Login or Home. A separate `MissingConfigApp` shows the Supabase build
  define instructions when the app is compiled without a project.
- **Actions:** none.

### P-02 — Team login

- **Where:** `LoginScreen`.
- **Contains:** crewmate avatar, “Task Ops 5” wordmark, short sign-in instruction, team-name field,
  password field with show/hide, inline error, `DEPLOY` button, “One device per team. No sign-up.”
- **States:** idle, submitting (button spinner), auth error, invalid fields.
- **Notes:** no email, join code, social login, or self sign-up. Password validation uses a
  6-character minimum on the client.

### P-03 — Location permission

- **Where:** `LocationPermissionScreen`, before Home.
- **Contains:** location icon, “Location is required”, why the app needs it during the event,
  “Without location, riddles and arrivals cannot be verified”, `Allow location`, and a note that it
  can be changed in Android settings.
- **Permanently denied:** red explanation plus `Open settings`.
- **Actions:** request permission, open Android settings.

### P-04 — Home / Mission Log

- **Where:** `AuthenticatedHome` → `HomeScreen`.
- **App bar:** team name, compact points/energy chips, settings gear.
- **Bottom nav:** only for live/rush/paused.
- **Offline:** yellow “Offline — showing the last update.” banner.
- **Loading:** centred spinner.
- **Error:** message and `Retry`.

**Lobby state (phase `lobby`)**

- Hourglass icon, “The event starts soon”, “Riddles open when the organiser starts the event.”
- No bottom nav.

**Play state (live / rush / paused)**

- `MISSION LOG` section header.
- `TeamHeader`: team avatar/name, `YOU` pill, `IMPOSTER` pill when applicable, points/energy chip.
- **Blackout card:** “Next zone blackout” / “Zone blackout active”, 4–5-zone copy or locked-zone
  count, live `mm:ss` timer, red/yellow console styling.
- **Paused event panel:** “The event is paused. You cannot start or resume riddles until it resumes.”
- **Imposter card** (imposter only): “Imposter power”, available / active / used summary, one-use
  power, opens Sabotage.
- **Active riddle card:** “Riddle in progress”, elapsed timer, riddle text, opens the riddle.
- **Paused riddles:** list of paused riddle tiles with elapsed time; tap resumes.
- **Zone sections:** “Riddles here”, optional `Blacked out` pill, task rows with state, gate pill,
  and tap-to-open; tapping the header opens the zone sheet.
- **Empty state:** “Move into a zone to unlock riddles.”
- **No shield badge** is shown in the current home header; only `YOU`, `IMPOSTER`, points and
  energy.

**Ended state (frozen / published)**

- Trophy icon, “Play closed” (frozen) or “Event ended” (published), explanatory copy.
- Own rank/points panel when ranked.
- Static top-three `Podium`.
- `Provisional standings` or `Final standings` list with rank/name/points.
- No bottom nav.

### P-05 — Map (normal mode)

- **Where:** `MapScreen` with no `mode`.
- **App bar:** “Map”, compact points/energy chips.
- **Bottom nav:** HOME / MAP / SHOP / RANKS.
- **Map surface:** Mapbox basemap with campus camera lock, dark outside-campus mask, zone
  fill/line/fog/stripe layers, own accuracy ring and puck, task flags, lootbox markers, radar
  markers, and meltdown sites. Mapbox attribution stays visible on the basemap.
- **Zone visuals:** unexplored = cloudy overlay; explored = normal/revealed/unread; blacked out =
  red diagonal stripes plus red edge; no zone numbers or labels for teams.
- **Legend (bottom left):** YOU, COMPLETED, LOOTBOX, BLACKOUT, UNEXPLORED.
- **Radar button (bottom left):** `Radar · <cost> energy`, `Radar · N owned`, or `Radar · Ns`
  while active.
- **Recenter FAB:** bottom-right.
- **Banners:** radar team count, lootbox in range (“tap the gold marker”), offline, refresh error,
  location unavailable, basemap error with retry/recreate.
- **Actions:** tap lootbox marker (sheet), tap reactor site (meltdown mode only), recenter, radar.
  Normal zone taps do nothing; the map is navigation only.
- **States:** loading, error + retry, Mapbox-token placeholder (“Set MAPBOX_ACCESS_TOKEN…”), stale
  cached map, live.

### P-06 — Zone sheet

- **Where:** bottom sheet from a home zone header.
- **Contains:** “This area”, `Blacked out` pill when relevant, “Riddles in this area”, and one task
  row per riddle.
- **Task rows:** icon/state, riddle text, `Unlocked` / `Arrived` / `Completed`, `Gate` pill, chevron
  when openable.
- **Actions:** open the riddle, open the gate when locked, dismiss. Coordinates are never shown.

### P-07 — Riddle session

- **Where:** `/riddle/:taskId`.
- **App bar:** title “Riddle”, live elapsed timer on the right when a session is active.
- **No bottom nav.**

**Active body**

- `Your riddle` header and `Hint` action (or `Hint shown` pill).
- Riddle text in a bordered console panel.
- Hint card when a hint has been revealed.
- Arrival panel when the server confirms arrival: “You’re here”, coordinates (only after arrival),
  “Find the volunteer.”
- Blocked message panel when the task cannot be completed (e.g. active sabotage/blackout).
- “Timer keeps running. Ask staff to pause.”
- `Complete task` primary button and a square map button.
- `Leave or pause` action.
- Inline error for a failed pause/unlock attempt.

**Claim-ready body (P-09)**

- “Show this to a volunteer” and “They scan it and enter your task points.”
- Team name and riddle text summary.
- 240 px QR in a white card, same short claim code underneath in monospace.
- `Time mm:ss`.
- “Leaving this screen cancels the code. The clock keeps running.”
- `Cancel and return` voids the live claim.

**Other states**

- **Paused/unlocked:** open-lock icon, “Paused”, “The clock is stopped. You can leave the riddle
  now.”, `Back to home`.
- **Finished:** check icon, “Task complete”, “The volunteer scored your task…”, `Back to home`.
- **Error:** retry body that reopens the session.
- **Loading:** spinner.

**Passcode sheet**

- “Leave this riddle”, explanation that any volunteer can stop the clock, passcode field,
  `Leave riddle` (any volunteer code) and `Pause with station volunteer` (station-scoped), inline
  error.
- The station pause path uses the same cubit but the server enforces the volunteer's station.

**Hint sheet (P-10)**

- “Use a hint?”, item description, hint cost, current energy, owned hint count, insufficient-energy
  and error states, `Buy and use` / `Use` confirmation, cancel.
- Purchases and uses are idempotent; the revealed hint appears in the riddle body.

### P-08 — Arrival state

- Not a separate route; a state of P-07.
- Appears only after the server-confirmed arrival, with coordinates and the “Find the volunteer”
  instruction. It does not appear from a local GPS guess.

### P-09 — Finish QR

- Not a separate route; the claim-ready state of P-07 described above.
- Shows the QR, short code, team/task summary, elapsed time, and the cancel action that voids the
  claim.

### P-10 — Hint sheet

- Bottom sheet described under P-07. Shows price, balance, owned count, buy/use action, and the
  already-used state.

### P-11 — Lootbox sheet

- **Where:** bottom sheet from a map lootbox marker.
- **Header:** tier badge/sprite, “Lootbox”, tier/distance summary.
- **Available and in range:** “You are in range. The reward is rolled on the server.” `Open
  lootbox`, cancel, opening spinner, inline error.
- **Already looted:** “Already looted”, holder name when known, `Close`.
- **Too far:** “Too far away”, distance and claim radius, `Close`.
- **Gate required:** “Gate required”, explanation, `Clear gate` (opens P-12 with a lootbox target),
  `Close`.
- **Reveal:** burst animation, reward title (`+N energy`, `+N points`, or “Imposter power”),
  resulting balances or “You are now the imposter.”, `Done`.
- **Tiers:** common and rare use different badge sprites and labels.

### P-12 — Security gate / mini-game

- **Where:** `/gate`, opened from a gated task or a gated lootbox.
- **Shell:** full-screen gradient, shield/code icon, target title, “SECURITY GATE” / “SECURITY GATE
  CLEARED”, timer, close button.
- **Progress panel:** game kind (`CODE DEBUG`, `WIRE ROUTING`, `TERMINAL`), percent, animated bar.
- **Intro card:** icon, label, headline, one-paragraph summary for the selected game.
- **Code debug:** code card with numbered lines, select the faulty line, choose a fix from the
  option cards, `Apply fix`, shake/error feedback, hint reveal.
- **Wire routing:** grid with IN and OUT, tap adjacent cells to draw a route, blocked-cell and
  non-adjacent feedback, route validation, hint reveal.
- **Terminal:** command bank, pick three commands in order, `Run sequence` / `Select 3 commands`,
  feedback, hint reveal, progress.
- **Success:** “Gate cleared”, target/name/time/pass rows, `Recording` / `Recorded` / `Not
  recorded`, retry on RPC failure, `Continue` (returns `true`), close without a pass returns
  `false`.
- **Errors:** wrong answer hint, invalid route, wrong sequence, RPC retry.

### P-13 — Shop

- **Where:** `/shop`.
- **App bar:** “Shop”, energy chip.
- **Bottom nav:** HOME / MAP / SHOP / RANKS.
- **Body:** energy card, “Items” and “Prices in energy”, item cards, “Energy comes from tasks and
  lootboxes. Purchases are final.”
- **Item card:** sprite/badge, name, description, owned count, active/used/limit/“No limit”,
  cost or “Not priced”, “Need N more” when short, `Use` for an owned shield/radar, `Buy` / `Max` /
  `Active` / `Used` / `Soon`.
- **Purchase sheet:** item, “Confirm before spending energy”, cost, current energy, owned/limit,
  insufficient-energy warning, error, `Buy for N energy`, cancel.
- **Radar use:** opens the map with the captured team list.
- **Shield use:** activates the shield and shows an “active until” toast.
- **States:** loading, error + retry, empty shop, stale/offline banner, limit reached, insufficient
  energy, success.

### P-14 — Radar

- **Control:** `Radar` button on the normal map, with cost/owned/active countdown.
- **Sheet:** “Radar”, “Reveal every team's position for 30 seconds.”, cost, owned, current energy,
  insufficient/error states, `Use radar` or `Buy and use radar`, cancel.
- **Map overlay:** every team's captured marker/name for 30 seconds, “Radar: N teams” banner,
  automatic expiry.

### P-15 — Leaderboard

- **Where:** `/leaderboard`.
- **App bar:** “Leaderboard”; bottom nav HOME / MAP / SHOP / RANKS.
- **Empty:** trophy icon, “The leaderboard opens when the event starts.”, pull to refresh.
- **Rush:** `RUSH FEVER` pill; masked top-three notice “Hidden until the finish.”; masked rows use
  `—`.
- **Rows:** astronaut avatar, rank badge (gold/silver/bronze for the top three), team name, `YOU`
  pill on the self row, points.
- **Self row:** appended below a divider when outside the visible top.
- **States:** loading, error + retry.
- **No podium on this screen**; the three-place podium is only on the event-ended home body.

### P-16 — Sabotage / imposter power

- **Where:** `/sabotage`.
- **App bar:** “Sabotage” and a `1 USE` pill while the power is available.
- **Loading / error:** spinner or message + retry.
- **Not imposter:** lock icon, “Imposter power”, “Only the imposter team can use sabotage.”, back.
- **Available body:**
  - “Imposter power available” status card.
  - “Choose sabotage”: **Zone block** (blocks 1–3 zones for 5–10 minutes) and **Reactor meltdown**
    (notifies teams, two sites).
  - Reactor consequence panel: every other team affected; active shield is spent; shielded teams
    cannot clear sites; clear both sites before the timer.
  - Zone block section: “Zones to block”, “Choose 1-3 zones on the map”, selected count, `Clear`,
    `Select zones on map` / `Change zones on map`, zone-pick error, `Use zone block`.
  - `This uses your one imposter power. It cannot be undone.`
- **Used body:** power active/used, sabotage kind, end time, effect explanation, back.
- **Result body:** “Meltdown started” or “Sabotage deployed”, active-until copy, blocked-zone count
  for a block, effect copy, back.
- **Confirm sheet:** “Start the meltdown?” / “Use zone block?”, one-use warning, zone count,
  consequence card, inline error, submit, cancel.
- **Zone picking:** map-only `/map?mode=zone_pick&max=3`; no numbered list.

### P-17 — Zone picker (map selection mode)

- **Where:** `/map?mode=zone_pick&max=3`.
- **App bar:** “Select zones”.
- **Map:** all zones explorable for selection; no zone numbers; selected zones get an opaque dark
  grey fill plus a white edge.
- **Selection bar:** centred `N/3 zones selected`, `Cancel` and `Confirm` in a safe-area card.
- **No normal map legend/radar/nav bar.**
- **Actions:** tap a zone to toggle it, confirm to return the selected ids, cancel to return null.
- **Limits:** maximum enforced by the map cubit; unavailable zones are not selectable.

### P-18 — Reactor meltdown

- **Alert dialog (from Home):** red “REACTOR MELTDOWN”, explanation, one row per site with
  fixed/red state, `N/2 sites fixed · N% penalty if it fails`, “Opening the reactor map…” when
  auto-open is active, `Open reactor map`.
- **Auto-open:** the home opens the map in meltdown mode after a short delay (3 s in production).
- **Map mode:** title “Reactor meltdown”, red surface/background, hazard stripe band, red banner
  with countdown and penalty, site-status pills, sites on the map, no bottom nav, normal layers
  detached.
- **Site sheet (P-19 manual half):** site label, green/red state, distance, code field, `Clear site`,
  close/cancel, inline error.
- **Shield used:** a separate dialog for a team whose Sabotage Shield absorbed the meltdown:
  “Shield used”, explanation that the shield is spent and the team is not affected, `Got it`.

### P-19 — Site QR scan

- **Implemented half:** the manual site-code sheet described in P-18. It accepts the code printed
  under the site QR and relies on a fresh, nearby server position. It calls the fix RPC directly;
  it does **not** open the P-12 gate on success, which is a PRD gap.
- **Not implemented:** camera preview/reticle/scanning of the printed QR.

### P-20 — Settings

- **Where:** `/settings`.
- **Contains:** app row (“Task Ops 5”, “Campus treasure hunt”), privacy-policy row showing
  `sites.google.com/view/taskops-privacy-policy`, and a red `Sign out` row.
- **Actions:** sign out clears the cached snapshot and returns to Login.
- **Current gap vs PRD:** no team name/colour, device/session details, sound/haptics toggles,
  Mapbox/data attribution, or app version on this screen.

### P-21 — Event ended

- Not a separate route; the frozen/published state of Home. Contains the podium, own result, final
  or provisional standings, and no bottom navigation.

### P-22 — Global offline / error

- Home: stale-snapshot banner, load error body with retry.
- Map: offline/last-known banner, refresh/location/basemap error banners, map error body with retry.
- Shop: offline “last saved shop” panel, error body with retry.
- Riddle/gate/lootbox: inline error and retry states.
- There is no single global blocking network screen; each screen owns its state.

### P-23 — AR lootbox scan

- Not implemented. There is no AR screen or camera surface in the player app on this branch.

---

## 4. Modal surfaces

| Surface | Opened from | Key contents |
| --- | --- | --- |
| Zone sheet (P-06) | Home zone header | “This area”, task rows, gate/state badges |
| Passcode sheet | Riddle `Leave or pause` | passcode field, leave vs station pause |
| Hint sheet (P-10) | Riddle `Hint` | cost, energy, owned, buy/use |
| Purchase sheet | Shop `Buy` | item, cost, balance, limit, confirm |
| Radar sheet (P-14) | Map radar button | cost, owned, energy, use/buy |
| Lootbox sheet (P-11) | Map gold marker | state, gate, open, reveal |
| Meltdown site sheet (P-19 manual) | Map site pill/marker | state, distance, code, clear |
| Sabotage confirm sheet | Sabotage submit | one-use warning, zones/count, consequences |
| Meltdown alert (P-18) | Home snapshot poll | site states, penalty, open map |
| Shield-used alert | Home snapshot poll | shield spent, team spared, got it |

---

## 5. Known gaps and design notes

- **P-19 camera scan** and **P-23 AR** are not implemented.
- **Settings (P-20)** is narrower than the PRD: no team identity, device, sound/haptics, Mapbox
  attribution, or app version.
- **Home shield badge** is not shown in the current `TeamHeader`; only `YOU`, `IMPOSTER`, points and
  energy are visible.
- **Leaderboard** has no podium; the podium is only on the event-ended home.
- **P-01** has no app mark; it is a spinner, plus a separate missing-config message.
- Normal map zone taps are intentionally inert; the zone picker is the only mode that accepts zone
  taps.
- The player map requires `MAPBOX_ACCESS_TOKEN` at build time; without it the map is a placeholder
  with a token hint.

---

## 6. Staff web appendix (`app_staff`, separate Flutter Web app)

One build serves both roles; the signed-in staff row selects `/admin` or `/volunteer`.

| Route | Screen | Contents |
| --- | --- | --- |
| `/splash`, `/login` | Staff splash / login | email + password, role-gated redirect |
| `/admin` | Admin console home | tiles: Event phase, Live map, Teams, Volunteers, Stations, Claim scan/score, Staff passcode, Sabotage/meltdown, Corrections, Audit/export; signed-in name; sign out |
| `/admin/phase` | Event phase | current phase, allowed transitions, slot reset dialog (archive + start time + energy), slot archives download |
| `/admin/teams` | Teams | event selector, team list with points/energy/imposter, create team (name/password/colour), reset password, per-team reset state |
| `/admin/staff`, `/admin/stations` | Staff & stations | Stations tab: create/edit name/lat/lng; Volunteers tab: create with name/email/password/station, assign station, reset password, activate/deactivate |
| `/admin/map` | Live map | Mapbox campus map (or token/canvas fallback), team markers/halo/last-seen; refresh |
| `/admin/sabotage` | Sabotage / meltdown | grant/remove imposter, inject zone block or reactor, cancel with reason, force resolve/fail, print site QR sheet |
| `/admin/corrections` | Corrections | check-in search, adjust team points with reason, void award |
| `/admin/audit` | Audit & export | audit feed with staff actor names, standings CSV preview/copy/download |
| `/admin/passcode` | Staff passcode | own rotating passcode, expiry, force rotation |
| `/volunteer` | Volunteer scanner | signed-in name/station, personal rotating passcode, scan claim QR, enter claim code, sign out |
| `/claim?mode=scan` / `/claim?mode=code` | Claim scoring | scan/type a claim, preview team/task/elapsed/state, volunteer points 0–100, quality note, redeem, success/error |

The staff live map needs a public `MAPBOX_ACCESS_TOKEN` at build time; the hosted Pages build shows
the token hint without it.

---

## 7. Source map

- Entry/router: `app_player/lib/main.dart`
- Auth: `features/auth/`
- Home/shell: `features/home/`
- Map/picker/radar: `features/map/`, `features/radar/`
- Riddle/gate: `features/riddle/`, `features/gate/`
- Shop/lootbox: `features/shop/`, `features/lootbox/`
- Sabotage/meltdown: `features/sabotage/`, `features/meltdown/`
- Leaderboard/settings: `features/leaderboard/`, `features/settings/`
- Permissions: `features/permissions/`
- Design system: `lib/ui/tokens.dart`, `lib/ui/theme.dart`, `lib/ui/widgets/`
