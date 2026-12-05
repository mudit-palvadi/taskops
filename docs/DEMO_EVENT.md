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
| Grid | 17 named POI zones from OpenStreetMap footprints (Academic Blocks 1–4, Cricket Ground, Running Ground, Tennis/Basketball/Football courts, North Square, Gazebo, Library, Administrative Block, Swimming Pool, Hostel D2, VIT Pond, MG Auditorium); no hex grid |
| Content | 2 stations / 2 tasks at the Tennis Court and Academic Block 3; no gates; all tasks pre-revealed to Demo Team; Demo Team starts with 100 test energy |
| Shop | Shield 40, Radar 30, Hint 20 energy; task energy reward 50; shield duration 600 s (placeholders) |
| Imposter | Unlock minute 20; zone block 600 s; 1–3 zones (placeholders) |
| Meltdown | Two demo sites (North/South); 480 s countdown; 40 m proximity; 90 s fresh position (placeholders) |
| Riddles | "Demo riddle 1–3: find the volunteer at station Zxx." |

> The pause sheet accepts the demo volunteer's current rotating code, not the old static `taskops`
> code. The staff app's passcode display lands in 1B.4; until then, run both lines below together in
> the SQL editor and type the returned code:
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
| Admin | `admin@taskops.com` | existing account |

The player app resolves the team name to its synthetic email and signs in with the password. The
volunteer and admin web surfaces use the email/password directly; the passcode display is 1B.4.

The demo volunteer is assigned to **Demo Station 1**; redemption and the pause code are
station-scoped.

## Reset

- Local: `supabase db reset` recreates the event, zones, tasks, team, and volunteer.
- Remote: run the contents of `supabase/seed.sql`. It deletes and recreates only the demo event
  and demo auth users; it does not touch the admin or other events.
- The demo event and accounts are safe to delete after testing.

## Notes

- The zones are named POI polygons, not hexes: the whole campus is walkable, and the spaces between
  the named places are neutral. The 17 footprints are demo shapes from OpenStreetMap; replace them
  with the final play-area polygons and approach buffers when the real content is mapped.
- The 2 riddles are placeholders; the real run targets 12–15.
- The shop costs, task energy reward, and shield duration are test placeholders; the real values are
  open in `PRD.md` §8.
- The demo event can grant Demo Team imposter after the seed; the 20-minute unlock is a placeholder.
  An admin can inject/cancel a zone block immediately.
- The demo team is not an imposter; grant it and start a meltdown via the P-16 or the admin inject.
  The site QRs are generated in the database but no RPC exposes them yet; read
  `meltdown_sites.qr_code` directly for the demo. The site coordinates are placeholders.
- The imposter marker clears when the zone block expires or the meltdown resolves/fails. An admin
  cancel returns the power and keeps the marker.
- The seed inserts the demo auth users directly so a single SQL run produces a working login.
  Real teams should continue to use the `admin-teams` Edge Function.
- The demo credentials are test-only. Rotate them (reset the team password or delete the demo
  users) before a public production listing if the repository is shared.
- Phase shortcuts: an admin can freeze/publish the demo via `rpc_admin_set_phase`; the player
  reacts on the next realtime event or snapshot refresh. Real events also advance automatically
  through the `taskops-advance-phases` pg_cron job (30-minute rush window); the demo has no end
  time, so that job leaves it live.
