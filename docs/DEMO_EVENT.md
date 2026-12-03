# Demo event (placeholders)

Test-only data created by `supabase/seed.sql`. It is **not** the real campus event and does not
decide the open product values in `PRD.md` §8.

## Event

| | |
|---|---|
| Name | Campus Demo (placeholders) |
| Phase | `live` on seed; no end time, so it stays live until an admin freezes it |
| Timezone | Asia/Kolkata |
| Passcode | `taskops` (used by the pause sheet) |
| Center | 12.9716, 77.5946 (Bengaluru placeholder) |
| Grid | 12 hex zones, 120 m cells, 3-cell radius (placeholders) |
| Content | 3 stations / 3 tasks, no gates; all tasks pre-revealed to Demo Team |
| Riddles | "Demo riddle 1–3: find the volunteer at station Zxx." |

> The demo still uses the static `taskops` passcode. The per-volunteer rotating passcode in
> `PRD.md` §3.3 / `ARCHITECTURE.md` §8.1 is not implemented yet (1A.12); update this run book when
> it lands.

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
volunteer and admin surfaces use the email/password directly once their web apps exist.

The demo volunteer is assigned to **Demo Station 1**; redemption is station-scoped.

## Reset

- Local: `supabase db reset` recreates the event, grid, tasks, team, and volunteer.
- Remote: run the contents of `supabase/seed.sql`. It deletes and recreates only the demo event
  and demo auth users; it does not touch the admin or other events.
- The demo event and accounts are safe to delete after testing.

## Notes

- The grid size and campus are open; the seed uses 120 m cells and a 3-cell radius, producing 12
  zones. Replace the center and size when the campus is confirmed.
- The 3 riddles are placeholders; the real run targets 12–15.
- The seed inserts the demo auth users directly so a single SQL run produces a working login.
  Real teams should continue to use the `admin-teams` Edge Function.
- The demo credentials are test-only. Rotate them (reset the team password or delete the demo
  users) before a public production listing if the repository is shared.
- Phase shortcuts: an admin can freeze/publish the demo via `rpc_admin_set_phase`; the player
  reacts on the next realtime event or snapshot refresh. Real events also advance automatically
  through the `taskops-advance-phases` pg_cron job (30-minute rush window); the demo has no end
  time, so that job leaves it live.
