# Demo event (placeholders)

Test-only data created by `supabase/seed.sql`. It is **not** the real campus event and does not
decide the open product values in `PRD.md` §8.

## Event

| | |
|---|---|
| Name | Campus Demo (placeholders) |
| Phase | `live` on seed; no end time, so it stays live until an admin freezes it |
| Timezone | Asia/Kolkata |
| Passcode | Per-volunteer rotating code; see below |
| Center | 12.8428815, 80.1545436 (VIT Chennai; placeholder) |
| Grid | Hex grid clipped to the event owner's play-area outline (supplied 2026-12-08); **80 m** cell edge (placeholder); **37 zones**, labelled from the full 102-cell campus grid (Z09, Z10, Z11, …) rather than renumbered; no zone extends outside the outline |
| Content | 2 stations / 2 tasks at the Tennis Court and Academic Block 3; demo riddle 2 is gated and riddle 1 is ungated so both flows are visible; all tasks pre-revealed to Demo Team; Demo Team starts with 100 test energy |
| Shop | Shield 40, Radar 30, Hint 20 energy; task energy reward 50; shield duration 600 s (placeholders) |
| Imposter | Unlock minute 20; zone block 600 s; 1–3 zones (placeholders) |
| Meltdown | Two demo sites (North/South); 480 s countdown; 40 m proximity; 90 s fresh position (placeholders) |
| Rotations | Every **20 minutes**, **4–5 random zones** for **3 minutes** (placeholders); home countdown; blocked zones render with red diagonal stripes on the map |
| Lootboxes | Only the **25 zones** in `lootbox_zone_labels` (Z11…Z76); one box per **2–3 allowed zones** (**9 or 13 boxes**), every fifth rare, **every box gated**; 40 m claim radius; weights common 75/20/5 and rare 55/35/10 (placeholders) |
| Riddles | "Demo riddle 1–3: find the volunteer at station Zxx." |

> The pause sheet accepts the demo volunteer's current rotating code, not the old static `taskops`
> code. The volunteer and admin staff apps display the caller's rotating code; the SQL below prints
> it for a server-side check:
>
> ```sql
> select set_config('request.jwt.claims', json_build_object('sub', (select auth_uid from public.staff where display_name = 'Demo Volunteer'), 'role', 'authenticated')::text, true);
> select public.rpc_staff_passcode();
> ```
>
> The code rotates every five minutes; the demo config uses 6 digits and a 30-second grace as test
> placeholders.

The placeholder center is not a campus decision. Arrival coordinates require a server-confirmed
position report at the station; use a mock location app at the coordinates or physically visit
them. The riddle flow itself works from anywhere because the tasks are pre-revealed.

## Accounts

| Surface | Login | Password |
|---|---|---|
| Player app | Team name **Demo Team** | `TaskOpsDemo2026!` |
| Volunteer | `demo-volunteer@taskops.example` | `TaskOpsVol2026!` |
| Volunteer creation | Admin → Staff & stations → Volunteers → New volunteer: display name, optional email, optional password (blank generates one), station |
| Admin 1 | `admin@taskops.com` | `TaskOpsAdmin2026!` |
| Admin 2 | `admin2@taskops.com` | `TaskOpsAdmin2026!` |
| Admin 3 | `admin3@taskops.com` | `TaskOpsAdmin2026!` |

The three admin logins share the demo password above. Rotate or remove them before a public
production event; see `POTENTIAL_ISSUES.md` PI-26.

The player app resolves the team name to its synthetic email and signs in with the password. The
volunteer and admin web surfaces use the email/password directly; the passcode display is 1B.4.

The demo volunteer is assigned to **Demo Station 1**; redemption and the pause code are
station-scoped.

## Reset

- Local: `supabase db reset` recreates the event, zones, tasks, team, and volunteer.
- Remote: run the contents of `supabase/seed.sql`. It deletes and recreates only the demo event
  and demo auth users; it does not touch the admin or other events.
- Between two demo slots: use **Admin console → Event phase → Reset for next slot**. It archives the
  current slot, clears scores/energy/progress/claims, restores the same fixed lootboxes, and sets the
  next start time plus starting energy. Use **Slot archives** to download the archived slot JSON.
- The demo event and accounts are safe to delete after testing.

## Notes

- The zones are a hexagonal grid clipped to the event owner's play-area outline, not authored POI
  polygons. Every hex that touches the outline is clipped to it, so no zone extends outside the play
  area. Labels come from the full 102-cell campus grid, so a clipped zone keeps its campus name
  (`Z11`, `Z68`, …) and the list is stable across re-seeds. The **80 m** cell edge is a placeholder;
  the real cell size is still open. The two task/station points keep the old Tennis Court and
  Academic Block 3 coordinates and snap to the nearest hex for `zone_id`.
- Zones are fogged until first visited. The demo team's current zone is backfilled from its
  position; move into another zone to clear it. Normal map taps do not reveal riddles.
- The 2 riddles are placeholders; the real run targets 12–15.
- The shop costs, task energy reward, and shield duration are test placeholders; the real values are
  open in `PRD.md` §8.
- The demo event can grant Demo Team imposter after the seed; the 20-minute unlock is a placeholder.
  An admin can inject/cancel a zone block immediately.
- Demo lootboxes spawn only inside the 25 zones configured in `lootbox_zone_labels`, one box per
  2–3 allowed zones (9 or 13 boxes), with every fifth box rare. Every box carries a gate and must pass
  its mini-game before it can be opened. Boxes show on the map only in the team's current hex. The
  40 m claim radius and the drop weights
  (common 75/20/5 energy 25 / points 10 / imposter; rare 55/35/10 energy 50 / points 25 / imposter;
  default energy 25) are **demo placeholders**. The real values are open in `PRD.md` §8. A repeated
  seed keeps the existing boxes; a slot reset deletes them and re-rolls the set. The imposter reward
  is filtered before `starts_at + imposter_unlock_minute` and for a team that is already the
  imposter.
- The demo team is not an imposter; grant it and start a meltdown via the P-16 or the admin inject.
  The demo sites are **North** at Academic Block 3 (12.8438682, 80.1548591) and **South** at the
  Tennis Court (12.8429386, 80.1531055); these coordinates and the 40 m proximity/90 s freshness
  values are placeholders. An active meltdown raises the player alert and opens the red map with both
  sites. The site QRs are generated in the database; the player's P-19 fallback accepts the code
  printed under the QR, and the sabotage screen prints both through `rpc_admin_meltdown`. Camera
  scanning remains.
- The imposter marker clears when the zone block expires or the meltdown resolves/fails. An admin
  cancel or force-resolve/fail also clears it; the power must be granted again to reuse it.
- Rotating blackouts run every **20 minutes** for **3 minutes** over **4–5 randomly chosen zones**
  (`rotation_zone_count = 5` means 4 or 5). The blocked zones are independent of fog and render with
  red diagonal stripes. Rotation has no shield/imposter exemption: new reveals and check-ins inside
  an active rotation zone are refused. The home shows the next or active countdown. These are demo
  placeholders for the open values in `PRD.md` §8.
- The gate mini-game system is live: every lootbox is gated, and every riddle has a 70% chance at
  creation to be gated. The demo fixture deliberately gates riddle 2 (the revealed riddle) and
  leaves riddle 1 ungated so both flows are visible. The puzzle is derived deterministically from
  the target id.
- The seed inserts the demo auth users directly so a single SQL run produces a working login.
  Real teams should continue to use the `admin-teams` Edge Function.
- The demo credentials are test-only. Rotate them (reset the team password or delete the demo
  users) before a public production listing if the repository is shared.
- Phase shortcuts: an admin can freeze/publish the demo via `rpc_admin_set_phase`; the player
  reacts on the next realtime event or snapshot refresh. Real events also advance automatically
  through the `taskops-advance-phases` pg_cron job (30-minute rush window); the demo has no end
  time, so that job leaves it live.
