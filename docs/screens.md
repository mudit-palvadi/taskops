# Task Ops 5 — Screen & popup inventory

All player screens, sub-states, sheets, dialogs, and popups on the PR 50 `ui/design-system`
branch (`541994f`), plus the separate staff web surfaces. Each entry describes what the surface
does or contains.

## Player app

### Entry

| Surface | What it does / contains |
| --- | --- |
| Splash / bootstrap | Starfield + progress spinner while the saved session is restored. |
| Missing config | Message shown when the build has no Supabase URL/publishable key. |
| Team login | Team-name and password fields, show/hide password, `DEPLOY`, inline error, “One device per team. No sign-up.” |
| Location permission | Explains why location is needed; `Allow location`; when permanently denied, a red notice and `Open settings`. |

### Home / Mission Log

| Surface | What it does / contains |
| --- | --- |
| Home — lobby | Hourglass, “The event starts soon”; no riddles until the organiser starts. |
| Home — live/rush | Mission Log header, team card (avatar, `YOU`/`IMPOSTER`, points/energy), blackout card, imposter card, active riddle card, paused riddles, zone sections. |
| Home — paused | Same layout with a red “event is paused” panel and disabled riddle actions. |
| Home — frozen | “Play closed”, provisional standings, own result, top-three podium. |
| Home — published | “Event ended”, final standings, own result, top-three podium. |
| Home — empty | “Move into a zone to unlock riddles.” |
| Home — loading/error | Spinner, or error message with `Retry`. |
| Blackout card | Next or active rotating blackout, locked-zone count, live countdown; red when active. |
| Imposter card | Imposter power available/active/used summary; opens Sabotage. |
| Active riddle card | “Riddle in progress”, elapsed timer, riddle text; opens the riddle. |
| Paused riddle tile | Paused riddle + elapsed time; tap to resume. |
| Zone section | “Riddles here”, blacked-out pill, riddle rows with state/gate badge; opens the zone sheet or a riddle. |
| Offline banner | “Offline — showing the last update.” above the home content. |

### Map

| Surface | What it does / contains |
| --- | --- |
| Map — normal | Mapbox campus map, zones/fog, blackout stripes, own puck/accuracy ring, flags, lootboxes, radar markers; points/energy chips; legend, radar button, recenter, bottom nav. |
| Map — banners | Radar team count, lootbox in range, offline, refresh error, location unavailable, basemap error with retry. |
| Map — loading/error | Spinner, or map error with `Retry`. |
| Map — no token | Placeholder explaining that a public Mapbox token is needed. |
| Map — zone picker | “Select zones”, tap-to-toggle, opaque dark-grey selected zones, `N/3 zones selected`, `Cancel`, `Confirm`; no bottom nav. |
| Map — meltdown | Red surface, hazard stripe band, countdown/penalty banner, site-status pills, reactor sites; normal layers hidden, no bottom nav. |
| Zone sheet | “This area”, optional blacked-out pill, riddle rows with unlocked/arrived/completed/gate state; opens a riddle or its gate. |

### Riddle

| Surface | What it does / contains |
| --- | --- |
| Riddle — loading/error | Spinner, or error with `Try again`. |
| Riddle — active | “Your riddle”, text panel, hint action, hint card, blocked-task warning, live timer in the app bar, `Complete task`, map shortcut, `Leave or pause`. |
| Riddle — arrival panel | “You’re here”, confirmed coordinates, “Find the volunteer.” |
| Riddle — finish QR | Large QR, short claim code, team/task summary, elapsed time, `Cancel and return` (voids the claim). |
| Riddle — paused | “Paused”, clock-stopped explanation, `Back to home`. |
| Riddle — finished | “Task complete”, scored explanation, `Back to home`. |
| Passcode sheet | “Leave this riddle”, volunteer code field, `Leave riddle` (any volunteer), `Pause with station volunteer`, inline error. |
| Hint sheet | “Use a hint?”, cost, energy, owned count, insufficient-energy/error states, buy/use action. |

### Lootboxes, gates, radar

| Surface | What it does / contains |
| --- | --- |
| Lootbox sheet — header | Tier badge/sprite, “Lootbox”, tier and distance summary. |
| Lootbox sheet — available | “You are in range”, server-rolled reward note, `Open lootbox`, `Cancel`, opening spinner, error. |
| Lootbox sheet — too far | “Too far away”, distance and claim radius, `Close`. |
| Lootbox sheet — already looted | Holder name, `Close`. |
| Lootbox sheet — gate | “Gate required”, `Clear gate`, `Close`. |
| Lootbox sheet — reveal | Reward burst, `+N energy` / `+N points` / “Imposter power”, resulting balances, `Done`. |
| Gate — shell | Target title, “SECURITY GATE”, timer, close; game name, progress percent/bar. |
| Gate — code debug | Code lines, pick faulty line, fix options, `Apply fix`, error shake, hint. |
| Gate — wire routing | IN→OUT grid; tap adjacent cells, blocked-cell feedback, route validation, hint. |
| Gate — terminal | Command bank; pick three in order, `Run sequence`, feedback, hint. |
| Gate — success | “Gate cleared”, target/name/time/pass rows, recording/retry state, `Continue`. |
| Radar sheet | “Radar”, 30-second reveal copy, cost, owned, energy, insufficient/error states, use or buy-and-use. |
| Radar overlay | Every team’s marker/name on the map for 30 seconds + “Radar: N teams” banner, auto-expiry. |

### Shop & leaderboard

| Surface | What it does / contains |
| --- | --- |
| Shop | Energy card, item list with sprites/descriptions, owned/active/used/limit state, cost, buy/use actions, offline and empty states. |
| Purchase sheet | Item, cost, balance, limit, insufficient-energy warning, error, `Buy for N energy`, cancel. |
| Leaderboard — empty | “The leaderboard opens when the event starts.” |
| Leaderboard — rush | `RUSH FEVER` pill, “Hidden until the finish.”, masked top-three points. |
| Leaderboard — rows | Avatar, rank badge, team name, `YOU` pill, points; own row appended when outside the top list. |
| Leaderboard — loading/error | Spinner, or error with `Try again`. |

### Sabotage

| Surface | What it does / contains |
| --- | --- |
| Sabotage — loading/error | Spinner, or error with retry. |
| Sabotage — not imposter | Lock icon, “Only the imposter team can use sabotage.” |
| Sabotage — available | Power status, zone-block vs reactor choice, reactor consequence card, zone count/clear/map picker, use button. |
| Sabotage — used | Power active/used, kind, end/ended time, effect explanation. |
| Sabotage — result | “Meltdown started” or “Sabotage deployed”, active-until copy, blocked-zone count, back. |
| Sabotage — confirm sheet | One-use warning, zone count, consequence card, error, submit, cancel. |

### Meltdown & settings

| Surface | What it does / contains |
| --- | --- |
| Meltdown alert dialog | Red “REACTOR MELTDOWN”, both sites and their states, fixed count/penalty, `Open reactor map`; auto-opens the map after a short delay. |
| Meltdown site sheet | Site label/state, distance, site-code field, `Clear site`, close/cancel, error. |
| Shield-used dialog | “Shield used”, explains the shield absorbed the meltdown and is spent; `Got it`. |
| Settings | App identity, privacy-policy URL, red `Sign out` (clears cache and returns to login). |
| Global offline/error | Per-screen banners and retry bodies on Home, Map, Shop, Riddle, Gate, and Lootbox. |
| Bottom navigation | HOME / MAP / SHOP / RANKS on Home (live/rush/paused), normal Map, Shop, and Leaderboard. |

## Staff web app

| Surface | What it does / contains |
| --- | --- |
| Staff splash / login | Email + password; role gate redirects to admin or volunteer. |
| Admin console | Tiles: Event phase, Live map, Teams, Volunteers, Stations, Claim scan/score, Staff passcode, Sabotage/meltdown, Corrections, Audit/export; sign out. |
| Event phase | Current phase, allowed transitions, “Reset for next slot” dialog (archive, start time, energy), slot-archives dialog (list/download). |
| Teams | Event selector, team list with points/energy/imposter; create team (name/password/colour); reset password; reset team state. |
| Stations | Station list; create/edit station name and pick the location on the campus map (fallback canvas without a token); delete a station, with a linked-riddle warning. |
| Volunteers | Volunteer list; create with name/email/password/station; assign station; reset password; activate/deactivate; delete a volunteer login (admins cannot be deleted). |
| Live map | Campus map or fallback canvas; team markers with names/last-seen; every lootbox with available/rare/looted state and holder; exact riddle and station points; zone boundaries and blackouts; layer toggles; legend; refresh. |
| Sabotage / meltdown | Grant/remove imposter; inject zone block or reactor; cancel with reason; force resolve/fail; print site QR sheet. |
| Corrections | Check-in search; adjust team points with reason; void award. |
| Audit & export | Audit feed with staff actor names; standings CSV preview, copy, download. |
| Staff passcode | Own rotating passcode, expiry, force rotation. |
| Volunteer scanner | Signed-in name/station, personal rotating passcode, `Scan claim QR`, `Enter claim code`, sign out. |
| Claim scoring | Scan or type a claim; preview team/task/elapsed/state; volunteer points and quality; redeem; success/error. |
