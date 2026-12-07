# Task Ops 5 — Product Requirements

**Role:** product spec. This file owns what the product does and every product number.
**Status:** approved behaviours, with the open values listed in §8.
**Structure:** `ARCHITECTURE.md` · **Plan:** `Phases.md` · **Progress:** `Memory.md` · **Risks:** `POTENTIAL_ISSUES.md`

---

## 1. Product summary

Task Ops 5 turns a campus treasure hunt into a zone-based strategy game. Teams explore a
named-place campus map, unlock riddles by moving between zones, guess where each riddle points,
complete physical tasks at volunteer-run stations, open shared lootboxes, and deploy sabotage
against each other.

The product is three surfaces over one server-authoritative game state:

| Surface | Platform | Who uses it |
| --- | --- | --- |
| Player app | Android | one device per team |
| Volunteer app | Web | station staff, on a phone browser or laptop |
| Admin console | Web | event organiser |

## 2. Scale and operating conditions

| Fact | Value |
| --- | --- |
| Teams per run | 12–15 |
| Devices per team | 1 |
| Staff | 3 × the number of riddles |
| Network | every device on its own strong cellular data |
| Campus wifi | not assumed, not required |
| Zone model | hex zone grid over the campus; final cell size/coverage open (§8) |
| Run length | **open** (§8) |
| Number of riddles | 12–15 (may change) |

## 3. Player surface

### 3.1 Login and identity

- The admin registers each team before the event. The team tells the admin its name and chosen
  password; the admin creates the account.
- The team logs in on **one device** with its team name and password. There is no self-signup, no
  email, and no anonymous account.
- One device per team is enforced at distribution, not by the app. The app does not bind a device.
- A forgotten password is reset by the admin, not by an email loop.

### 3.2 Map

- The map shows the campus, named zones, the team's **own** position, revealed riddles, permanent
  flags for completed tasks, lootboxes, and active blackouts.
- Zones start **unexplored and cloudy**. A zone becomes clear only after the team reports a position
  inside it. An unexplored zone never reveals whether it contains a riddle.
- Tapping a zone does **not** open its riddles or a zone sheet; the map is for navigation only.
- A completed task is marked by a flag at the task's exact point; the zone itself is not filled.
- **No other team is ever shown on the map.** The only way to see other teams is to buy a radar.
- A riddle screen has a floating map button at the bottom. It opens the map **over** the riddle;
  returning from the map goes back to the riddle, never to the riddle list.
- A task's exact location is never drawn before the team physically arrives.

### 3.3 Riddles and the timer

- Every riddle has a **70% chance** to carry a gate when it is created. A gated riddle must pass its
  mini-game before the riddle session can start; an ungated riddle opens directly.
- Entering a zone unlocks the riddles of nearby zones. Riddles are presented as **text only**; the
  location they point to is never sent to the device before arrival.
- Opening a riddle starts a session and a timer. The riddle screen is locked: the team cannot
  return to the list or home without a staff passcode.
- A staff passcode pauses the session. Staff use it when a station is crowded, so
  the team can attempt another riddle and come back. Any active volunteer can also **exit** a
  riddle the team cannot reach the station volunteer for; an exit stops the clock the same way.
- Each active volunteer has a **personal rotating passcode**, shown only to that volunteer in the
  staff app. An admin has a personal code that can pause or exit any station. Codes rotate every
  five minutes (grace and format are open in §8).
- The code identifies the staff member. A volunteer's code only pauses riddles at the volunteer's
  own station; **any volunteer's code can exit** a riddle so the team can try another. An admin's
  code can pause or exit any station. Every accepted pause or exit is audited against the staff
  member.
- The rotating passcode is **not** a login password. A volunteer's login is personal and static;
  the passcode is short-lived.
- A volunteer types their current code on the team's device. It pauses or exits the session, closes
  the current interval, and voids a live finish claim; it does not score or close the task.
- Because a volunteer shows the code to enter it on a team's device, a team that sees it could use
  it until the next rotation. Per-volunteer attribution, station scoping for normal pauses,
  rotation, and rate limiting are the mitigations, not a hard guarantee; see §8 and
  `POTENTIAL_ISSUES.md` PI-17.
- Any number of riddles may be **paused**; only one may be **active**.
- Re-entering a paused riddle resumes its clock.
- The clock is the sum of active intervals recorded on the server. Turning the device off,
  closing the app, or changing the device clock cannot stop it.
- When the team reaches the task location, the app reveals the marker and asks them to find the
  volunteer.

### 3.4 Completing a task

- The team completes the physical task and hands the device to the volunteer, who presses
  **Complete task**.
- The device shows a QR containing the elapsed time, team id, and task id.
- If the QR page is dismissed with the back icon, the QR is voided and the team returns to the
  riddle with the clock still running. A new QR is generated when the volunteer completes the task
  again.
- The volunteer scans the QR and enters the team's points. The server computes the final score and
  updates the leaderboard.
- Only the volunteer can score. There is no team-side override, and a team without a QR is not
  scored.

### 3.5 Scoring

The specification formula is authoritative:

```
Total task score = (base points × time multiplier) + volunteer points
```

- The time multiplier decays 10% per 5 minutes down to a floor of 50%.
- Volunteer performance points are entered by the volunteer at scoring time.
- Whether the decay runs on the paused-active clock is **open** (§8).
- Leaderboard rank is by total score. During the final 30 minutes the top three are masked.

### 3.6 Lootboxes

- Every lootbox carries a gate; it must be passed before the box can be opened.
- Lootboxes exist at fixed points and are revealed when the team is nearby. Each spawn places **one
  box for every 2–3 zones**, chosen at random; every fifth box is currently rare.
- A spawn or slot reset re-rolls the zone set; a fixed `lootbox_spawns` config remains as a fallback.
- A lootbox has one global state. The first team to claim it wins; later arrivals see
  "Already Looted".
- Rewards are energy, points, or imposter power, rolled at claim time from the event drop tables.
- Between slots, the admin reset returns every box to `available` at its original fixed point; only
  the claims are cleared.
- Imposter power does not appear before minute 20.
- Exact reward weights are **open** (§8).

### 3.7 Energy and shop

| Item | Purchase limit | Effect |
| --- | --- | --- |
| Sabotage Shield | 1 per team | absorbs one imposter sabotage: zone blocks do not apply, and a reactor meltdown is absorbed but the shield is spent |
| Radar | no limit | reveals every team's position for 30 seconds; the item is never consumed |
| Riddle Hint | multiple | reveals an extra clue |

Energy comes from tasks and lootboxes. Costs are **open** (§8).

### 3.8 Sabotage

An imposter team may use its power once, choosing one of two sabotages. The imposter marker is
shown while the power is available or its sabotage is active; it clears when the zone block expires,
the meltdown resolves or fails, or an admin cancels/force-resolves the sabotage.

**Zone block**

- Blocks 1–3 chosen zones for 5–10 minutes.
- Teams inside are notified and cannot score tasks there.
- The imposter team and any team with an active Sabotage Shield can still score.
- Rotating blackouts also exist every 20 minutes as a map dynamic.

**Reactor meltdown**

- Notifies every team except the imposter team and any team whose Sabotage Shield absorbs it. The map
  switches to a meltdown state: normal layers are hidden and two red sites are shown.
- Each site has a printed QR. Scanning it on site opens a mini-game; completing it turns the site
  green.
- The meltdown ends when both sites are green.
- Two distinct teams and two distinct sites are required.
- The countdown is 8 minutes. The penalty escalates 10%, 15%, 20%, 25% every 2 minutes.
- On failure, every affected team loses the penalty percentage and the total is awarded to the
  imposter. On success, the clearing teams receive the projected payout per the split rule.
- A team with an active Sabotage Shield is spared: its shield is spent when the meltdown starts, it
  does not see the meltdown state, it cannot clear the sites, and it gets a shield-used alert.

### 3.9 Rush Fever

The final 30 minutes: task multiplier 1.5×, lootbox energy drops 2×, and the top three leaderboard
positions are masked.

### 3.10 Participant screen requirements

Every screen must handle loading, empty, error, and offline states. Coordinates, timings, and radii
shown to the player are the configured values, never hardcoded.

**Entry**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-01 | Splash / bootstrap | app mark, progress indicator | restore session, sync clock, first snapshot; retry on failure |
| P-02 | Team login | team name and password fields, submit | wrong name or password; missing team; no email or join code |
| P-03 | Permissions | why location is needed for the player (no camera or notifications) | granted, denied, permanently denied with "open settings" |

**Map and home**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-04 | Home / riddle list | team header (name, colour, points, energy, imposter and shield badges), active riddle, paused riddles, zones with unlocked riddles, map FAB, shop / leaderboard / settings entries | empty, offline, pending award |
| P-05 | Map | basemap, zones (unexplored/cloudy, explored normal/revealed/unread/blacked out), own position and accuracy ring, flags, lootbox markers, radar overlay, meltdown mode | unexplored zones are cloudy and do not reveal riddles; no zone numbers or labels are shown; tapping a zone does nothing in normal mode (the zone picker still selects); close returns; no other team is visible outside an active radar; Mapbox attribution always visible |
| P-06 | Zone sheet | area title with no zone number, riddle rows with state (locked, unlocked, arrived, completed) and gate badge | tap opens P-07; locked row explains why; no coordinates |

**Riddle flow**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-07 | Riddle session (locked) | riddle text, zone, live timer, hint button, map FAB, **Complete task**, back action | nav to list/home blocked; passcode sheet; paused banner; arrival banner; no coordinates before arrival |
| P-08 | Arrival state | "you're here" banner, exact task marker, "find the volunteer" instruction | appears only after server-confirmed arrival; remains a state of P-07 |
| P-09 | Finish QR | full-screen QR, the same claim code as text underneath, team, task, elapsed time, "hand this to the volunteer" | back icon voids the claim and returns to P-07; offline and refresh states |
| P-10 | Hint sheet | hint cost, current energy, confirm, revealed clue | insufficient energy; already unlocked |

**Loot and gates**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-11 | Lootbox | proximity prompt, open action, gate when required, reward reveal (energy, points, imposter power) | available, already looted with holder, too far, opening |
| P-12 | Gate / mini-game | title, instructions, puzzle area, submit, progress | code debug, wire routing, terminal; fail and retry; success; cancel returns to the previous screen without passing |
| P-13 | Shop | energy balance, item list with cost, purchase limit, owned count, confirm | insufficient energy, limit reached, purchase success |
| P-14 | Radar overlay | every team on the map, remaining time, close | auto-expires; no interaction with markers |
| P-15 | Leaderboard | rank, team name and colour, points, own row highlighted | top three masked during rush; empty before the event starts |

**Sabotage**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-16 | Imposter / sabotage | power status (available, used), zone block and reactor options with consequences, confirm | cannot trigger before the unlock time; single use; cancel; zone blocks are chosen on the map, never from a numbered list |
| P-17 | Zone picker | map in selection mode, selected count, confirm and cancel | maximum selectable zones enforced; selected zones get an opaque dark-grey fill; unavailable zones disabled |
| P-18 | Meltdown | full-screen red state, countdown, two sites with red/green state, scan action | normal map layers hidden; restores on resolution or failure |
| P-19 | Site QR scan | camera preview, reticle, permission state | invalid QR, not close enough, success opens P-12, close |

**System**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-20 | Profile / settings | team name and colour, device, sound and haptics, Mapbox and data attribution, app version | read-only team identity |
| P-21 | Event ended | final standings, own result, frozen notice | no actions after publish; offline shows cached result |
| P-22 | Global error / offline | banner with last-updated time, retry | blocking and non-blocking variants |
| P-23 | AR lootbox scan | camera preview, projected 3D marker, reticle, scan progress | permission denied, no fix, outside radius, success |

**Modal surfaces to design:** staff passcode entry, purchase confirmation, gate success, radar
purchase confirmation, task-complete confirmation, network banner.

Design ownership is shared: B designs the B-owned screens with A's input, with no formal approval
gate. Implementation ownership is tracked in `split.md` §6.

## 4. Volunteer surface

The staff surface is a **web app** with two roles. The role is seeded in
`app_metadata.role`; the app loads the active staff row through `rpc_staff_me` and routes on the
staff row's role. The server enforces it again on every RPC.
The volunteer login password and the rotating staff passcode are different credentials; neither
replaces the other.

- A volunteer is allotted to exactly one station/task. A station can have several volunteers; a
  volunteer belongs to one station and sees only that station's task and the teams it may score.
- The volunteer scans a team's finish QR with the browser camera where available, or types the
  claim code shown under the QR. The app shows the team, task, and elapsed time; the volunteer
  enters quality and performance points and confirms. The server computes the total.
- The volunteer sees their own current rotating passcode and its expiry. They type it on a team's
  device to pause/back out a riddle at their station. The code does not work at another station.
- The volunteer app never shows a stale passcode as valid. Without a server response it shows an
  offline state.
- Volunteers cannot score without a claim, cannot close a session manually, cannot correct or void
  an award, and have no access to the admin dashboard.

## 5. Admin surface

The admin has full control and the only dashboard. An admin may perform every volunteer action at
any station, plus:

- Start, pause, and end the event; force the rush phase.
- Register a team from its name and password; reset a team's password.
- Create a volunteer with an email, password, and station; a blank password generates one; reset a
  login password; deactivate a volunteer to revoke their code; delete a volunteer login and staff
  row (admin accounts are protected from deletion).
- Create and edit a station by picking its point on the campus map; the fallback canvas still allows
  picking when no Mapbox token is configured. Delete a station; if it has linked riddles, the delete
  explicitly removes those riddles and their team progress after confirmation. Assigned volunteers
  are deactivated and unassigned so they can be moved to another station before reactivation.
- Reset one team's play state (points, energy, progress, claims, inventory, reveals, position) while
  keeping its login and name.
- Live map of every team position, every lootbox with its state, exact riddle and station points, and
  zone boundaries with active blackouts.
- Grant or remove imposter status manually; inject or cancel sabotage; force-resolve a meltdown.
- Correct points and energy with a reason; void an award.
- See their own rotating passcode and force a rotation.
- Review the audit log with the staff actor name, including the volunteer who entered an exit code,
  and export final standings.
- Run multiple slots: reset between slots archives the current slot, clears points, energy, progress,
  claims, and lootbox claims, keeps teams, riddles, zones, and stations, re-rolls lootbox placements,
  and sets the next slot's start time and starting energy.

## 6. Numbers the product claims

| Rule | Value | Source |
| --- | --- | --- |
| Teams per run | 12–15 | product |
| Devices per team | 1 | product |
| Run length | 3–4 hours (heat structure open) | product |
| Staff | 3 × riddles | product |
| Riddles per run | 12–15 (may change) | product |
| Riddle gate chance | 70% at creation | product |
| Lootbox gate | every lootbox | product |
| Zone block size | 1–3 zones | product |
| Zone block duration | 5–10 minutes | product |
| Rotating blackout interval | every 20 minutes | spec |
| Meltdown sites | 2 | spec |
| Meltdown clearing teams | 2 distinct | spec |
| Meltdown countdown | 8 minutes | spec |
| Meltdown penalty steps | 10%, 15%, 20%, 25% every 2 minutes | spec |
| Imposter unlock | minute 20 | spec |
| Decay | 10% per 5 minutes, floor 50% | spec |
| Rush window | final 30 minutes | spec |
| Rush task multiplier | 1.5× | spec |
| Rush energy multiplier | 2× | spec |
| Masked leaderboard positions | top 3 | spec |
| Shield purchase limit | 1 per team | spec |
| Radar reveal | all teams, a few seconds | product |
| Staff roles | admin (full control), volunteer (station-scoped scoring + passcode) | product |
| Staff passcode scope | one personal code per active staff member; volunteer code is station-scoped, admin code is not | product |
| Staff passcode rotation | every 5 minutes | product |
| Volunteer assignment | one station per volunteer; many volunteers per station | product |

## 7. Out of scope

- iOS distribution.
- A player web app.
- Background location.
- Offline map tiles.
- Anti-spoofing and anti-camping mechanics.
- Any paid service, billing account, or usage-based vendor.

## 8. Open product values

These are undecided. No value is assumed anywhere in the docs or code. The owner is this section.
Test/demo data is clearly labelled and does not decide these values.

1. **Zone grid and final coverage** — the player map now uses a hexagonal zone grid; the final cell
   size, campus coverage, and any approach buffers are open. *The demo seed uses 102 unclipped cells
   at an 80 m edge over the VIT bbox, labelled Z01…*
2. **Riddle count changes.** The current range is 12–15; staffing is 3× and moves with it. *The
   demo seed uses 2 placeholder riddles.*
3. **Run length and heat structure** — run length is **3–4 hours** (confirmed range); heat
   structure is still open. *The demo seed has no end time and stays live until an admin freezes
   it.*
4. **Decay basis** — does the 10%-per-5-minutes schedule run on the summed active time?
   *Currently implemented that way in `rpc_redeem_claim`; paused time does not decay. Confirm.*
5. **Rush ordering** — before or after the 50% floor clamp.
6. **Volunteer points** — flat, or decayed with the clock.
7. **Meltdown payout split** — 50% to each resolver, or 50% split between them. *The demo uses
   `each` as a placeholder.*
8. **Meltdown penalty scope** — points only, or energy as well. *The demo uses points only.*
9. **Shield vs meltdown** — decided 2026-12-06: an active shield absorbs a reactor meltdown and is
   spent; the team is spared and alerted.
10. **Lootbox reward weights** and claim radius. Spawn density is decided: one box per 2–3 random
    zones per spawn; rare cadence stays open.
11. **Item energy costs** — shield, radar, hint.
12. **Position sampling interval**, accuracy threshold, and arrival radius.
13. **Site proximity radius** and **lootbox claim radius**. *The demo uses 40 m for the site
    proximity.*
14. **Radar duration and purchase limit.** Resolved 2026-12-04: each team may buy one radar; it is
    active for 30 seconds. Resolved 2026-12-07: the radar has no purchase limit and is never
    consumed; every scan is active for 30 seconds and a new scan is refused while the current one
    is live.
15. **Rotating blackout zone count and duration.** *The demo uses 4–5 random zones for 3 minutes
    every 20 minutes; the interval is spec, the count and duration are placeholders.*
16. **Radar identity** — team names or markers only. *The current player overlay shows colored
    markers with team names; confirm whether names stay.*
17. **Finish QR validity** — does an unredeemed claim expire, or stay valid for the rest of the run?
18. **Staff passcode grace and format** — grace after a rotation (30–60 seconds proposed) and
    format/length (6 digits proposed). Codes are per staff member and rotate every 5 minutes; an
    admin can force a rotation.
19. **Staff passcode rate limit** — attempts per minute per team and per staff member. *The demo
    seed uses 10 as a placeholder.*
20. **Zone-block duration and shield duration** — the block is 5–10 minutes in §3.8; the exact
    block and the shield duration are open. One shield purchase per team is fixed. *The demo seed
    uses 600 seconds for the shield.*
21. **Task energy reward** - energy awarded when a task is redeemed. *The demo seed uses 50 as a
    placeholder.*
22. **Starting energy after a slot reset** — admin-entered per slot; the demo default is 100.

**Resolved 2026-12-02 (A + B):** per-volunteer codes, station-scoped; an admin code works at any
station; pauses are audited; one station per volunteer, many volunteers per station; admin creates,
assigns, and deactivates volunteers; typed claim-code fallback retained. The residual
shoulder-surfing risk is tracked as `POTENTIAL_ISSUES.md` PI-17.
