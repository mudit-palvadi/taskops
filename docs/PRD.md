# Task Ops 5 — Product Requirements

**Role:** product spec. This file owns what the product does and every product number.
**Status:** approved behaviours, with the open values listed in §8.
**Structure:** `ARCHITECTURE.md` · **Plan:** `Phases.md` · **Progress:** `Memory.md` · **Risks:** `POTENTIAL_ISSUES.md`

---

## 1. Product summary

Task Ops 5 turns a campus treasure hunt into a hex-grid strategy game. Teams explore a partitioned
campus map, unlock riddles by moving between zones, guess where each riddle points, complete
physical tasks at volunteer-run stations, open shared lootboxes, and deploy sabotage against each
other.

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
| Grid size | **open** (§8) |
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

- The map shows the campus, hex zones, the team's **own** position, revealed riddles, permanent
  flags for completed tasks, lootboxes, and active blackouts.
- **No other team is ever shown on the map.** The only way to see other teams is to buy a radar.
- A riddle screen has a floating map button at the bottom. It opens the map **over** the riddle;
  returning from the map goes back to the riddle, never to the riddle list.
- A task's exact location is never drawn before the team physically arrives.

### 3.3 Riddles and the timer

- Entering a zone unlocks the riddles of nearby zones. Riddles are presented as **text only**; the
  location they point to is never sent to the device before arrival.
- Opening a riddle starts a session and a timer. The riddle screen is locked: the team cannot
  return to the list or home without the event passcode.
- The passcode is held by staff and pauses the session. Staff use it when a station is crowded, so
  the team can attempt another riddle and come back.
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

- Lootboxes exist at fixed points and are revealed when the team is nearby.
- A lootbox has one global state. The first team to claim it wins; later arrivals see
  "Already Looted".
- Rewards are energy, points, or imposter power.
- Imposter power does not appear before minute 20.
- Exact reward weights are **open** (§8).

### 3.7 Energy and shop

| Item | Purchase limit | Effect |
| --- | --- | --- |
| Sabotage Shield | 1 per team | immunity to imposter zone blocks |
| Radar | multiple | reveals every team's position for a few seconds |
| Riddle Hint | multiple | reveals an extra clue |

Energy comes from tasks and lootboxes. Costs are **open** (§8).

### 3.8 Sabotage

An imposter team may use its power once, choosing one of two sabotages.

**Zone block**

- Blocks 1–3 chosen zones for 5–10 minutes.
- Teams inside are notified and cannot score tasks there.
- The imposter team and any team with an active Sabotage Shield can still score.
- Rotating blackouts also exist every 20 minutes as a map dynamic.

**Reactor meltdown**

- Notifies every team. The map switches to a meltdown state: normal layers are hidden and two red
  sites are shown.
- Each site has a printed QR. Scanning it on site opens a mini-game; completing it turns the site
  green.
- The meltdown ends when both sites are green.
- Two distinct teams and two distinct sites are required.
- The countdown is 8 minutes. The penalty escalates 10%, 15%, 20%, 25% every 2 minutes.
- On failure, every non-imposter team loses the penalty percentage and the total is awarded to the
  imposter. On success, the clearing teams receive the projected payout per the split rule.
- A shield does not protect against a meltdown.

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
| P-05 | Map | basemap, zones (normal, revealed, unread riddle, blacked out), own position and accuracy ring, flags, lootbox markers, radar overlay, meltdown mode | tap zone opens P-06; close returns; no other team is visible outside an active radar; Mapbox attribution always visible |
| P-06 | Zone sheet | zone label, riddle rows with state (locked, unlocked, arrived, completed) and gate badge | tap opens P-07; locked row explains why; no coordinates |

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
| P-16 | Imposter / sabotage | power status (available, used), zone block and reactor options with consequences, confirm | cannot trigger before the unlock time; single use; cancel |
| P-17 | Zone picker | map in selection mode, selected count, confirm and cancel | maximum selectable zones enforced; unavailable zones disabled |
| P-18 | Meltdown | full-screen red state, countdown, two sites with red/green state, scan action | normal map layers hidden; restores on resolution or failure |
| P-19 | Site QR scan | camera preview, reticle, permission state | invalid QR, not close enough, success opens P-12, close |

**System**

| ID | Screen | Must contain | States and actions |
| --- | --- | --- | --- |
| P-20 | Profile / settings | team name and colour, device, sound and haptics, Mapbox and data attribution, app version | read-only team identity |
| P-21 | Event ended | final standings, own result, frozen notice | no actions after publish; offline shows cached result |
| P-22 | Global error / offline | banner with last-updated time, retry | blocking and non-blocking variants |
| P-23 | AR lootbox scan | camera preview, projected 3D marker, reticle, scan progress | permission denied, no fix, outside radius, success |

**Modal surfaces to design:** event passcode entry, purchase confirmation, gate success, radar
purchase confirmation, task-complete confirmation, network banner.

Design ownership: Dev A designs every screen above and hands the B-owned screens to Dev B at Gate 0.
Implementation ownership is tracked in `split.md` §6.

## 4. Volunteer surface

The volunteer surface is a **web app**. Staff open it on a phone browser or a laptop; there is no
install.

- Each riddle is a station staffed by three volunteers. A volunteer sees only their station's
  tasks and the teams it is allowed to score.
- The volunteer scans a team's finish QR with the browser camera where available, or types the
  claim code shown under the QR. It then sees the team, task, and elapsed time, enters quality and
  performance points, and confirms.
- The volunteer may type the event passcode on a team's device to pause a riddle when the station
  is crowded.
- Volunteers cannot score without a claim and cannot close a session manually.

## 5. Admin surface

- Start, pause, and end the event; force the rush phase.
- Register a team from its name and password; reset a team's password.
- Live map of all team positions.
- Grant imposter status manually; inject or cancel sabotage; force-resolve a meltdown.
- Correct points with a reason; void an award.
- Create stations and bulk-create volunteer accounts (three per riddle).
- Set and rotate the event passcode.
- Review the audit log and export final standings.

## 6. Numbers the product claims

| Rule | Value | Source |
| --- | --- | --- |
| Teams per run | 12–15 | product |
| Devices per team | 1 | product |
| Run length | 3–4 hours (heat structure open) | product |
| Staff | 3 × riddles | product |
| Riddles per run | 12–15 (may change) | product |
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

1. **Grid size** — number of hex zones, or hex edge length. *The demo seed uses 120 m hex cells
   and a 3-cell radius as placeholders.*
2. **Riddle count changes.** The current range is 12–15; staffing is 3× and moves with it. *The
   demo seed uses 3 placeholder riddles.*
3. **Run length and heat structure** — run length is **3–4 hours** (confirmed range); heat
   structure is still open. *The demo seed has no end time and stays live until an admin freezes
   it.*
4. **Decay basis** — does the 10%-per-5-minutes schedule run on the summed active time?
   *Currently implemented that way in `rpc_redeem_claim`; paused time does not decay. Confirm.*
5. **Rush ordering** — before or after the 50% floor clamp.
6. **Volunteer points** — flat, or decayed with the clock.
7. **Meltdown payout split** — 50% to each resolver, or 50% split between them.
8. **Meltdown penalty scope** — points only, or energy as well.
9. **Shield vs meltdown** — currently designed as no protection.
10. **Lootbox reward weights** and claim radius.
11. **Item energy costs** — shield, radar, hint.
12. **Position sampling interval**, accuracy threshold, and arrival radius.
13. **Site proximity radius** and **lootbox claim radius**.
14. **Radar duration and cooldown.**
15. **Rotating blackout zone count and duration.**
16. **Radar identity** — team names or markers only.
17. **Finish QR validity** — does an unredeemed claim expire, or stay valid for the rest of the run?
