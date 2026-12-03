# Task Ops 5 — Potential Issues

**Role:** the single risk list. Keep IDs stable; mark a row resolved in place instead of deleting it.
**Structure:** `ARCHITECTURE.md` · **Progress:** `Memory.md`

| ID | Issue | Why it matters | Mitigation | Status |
| --- | --- | --- | --- | --- |
| PI-01 | Mapbox access token can be extracted from the sideloaded APK | A public mobile token cannot be URL-restricted; misuse consumes the account's free tier and can produce a bill | rotate the token immediately after the event, watch usage during it, keep the token out of the repo | Open |
| PI-02 | Basemap requires network | There is no offline map; a total data failure blanks the map | devices are on their own strong cellular data; riddle text and game state are cached so play continues without the basemap | Open |
| PI-03 | Supabase Free project pauses after 7 days idle | A paused project is an outage on event day | Cloudflare Worker keep-alive, GitHub Actions weekly check, unpause drill in rehearsal | Open |
| PI-04 | Supabase Free has no managed backups | The ledger is the record of the event; a bad write is unrecoverable without a dump | hourly `pg_dump --data-only` to a CI artifact during play, nightly full dump, restore test in Phase 5 | Open |
| PI-05 | Volunteer double-award or retry after a dropped response | Two ledger entries for one task inflate the score | ULID idempotency on every RPC plus `unique(team_id, task_id)` | Open |
| PI-06 | Volunteer scans and scores the wrong team | A team gains points it did not earn | the scan shows team, task, and elapsed before points are entered; admin can void an award | Open |
| PI-07 | Team presses **Complete task** before doing the task | An early QR would carry a shorter elapsed time and a higher score | leaving the QR page voids the claim; the volunteer regenerates at the real finish and controls the points | Open |
| PI-08 | Claim generated but never redeemed | The session stays active and that task is never scored | staff are present at the station; the team can pause and return, and the admin can void or abandon the session | Open |
| PI-09 | Cellular congestion at a crowded station | Position reports and scans slow down together | batched position writes, cached reads, volunteers can pause a riddle so the team is not blocked | Open |
| PI-10 | GPS drift at a task site | Arrival may not trigger, or the marker appears late | arrival radius is configurable, the AR fallback exists, the volunteer confirms the physical presence | Open |
| PI-11 | Supabase single-region outage | The event stops with no failover at this budget | accepted risk; paper scores at stations are the manual fallback | Open |
| PI-12 | Signing keystore lost | Every installed phone must uninstall and reinstall | keystore backed up offline in two locations | Open |
| PI-13 | A new RLS policy is wrong | One team could read another's data or write game state | RLS is default-deny, reviewed per migration, covered by pgTAP before merge | Open |
| PI-14 | Free-tier quota exceeded by a bug | A runaway loop could exhaust messages or egress | no tick-based broadcasts, coalescing outbox, usage check in the admin console | Open |
| PI-15 | An undecided rule surfaces mid-event | Staff improvise and the ledger becomes inconsistent | every undecided value is listed in `PRD.md` §8 and lives in `game_config`; admin overrides are audited | Open |
| PI-16 | Documentation drifts from the code | The next session works from wrong facts | every change updates `Memory.md` and the fact's owner; `Rules.md` §8 | Open |
| PI-17 | A team that sees a volunteer's personal passcode can use it until the next rotation | "Teams cannot pause themselves" is not enforceable against shoulder-surfing | per-volunteer attribution, station scoping, short rotation, rate limiting, and pause audit; residual risk accepted | Accepted |
| PI-18 | The passcode rotates between display and entry, or the volunteer is offline | False `invalid_passcode` or a stale code shown as valid | server-synced expiry and grace are live; the staff app's explicit offline state is 1B.4 | Open |
| PI-19 | A pause cannot be attributed to a volunteer | No accountability for pauses | resolved: per-volunteer code resolves to the staff row and the pause is audited | Resolved |
| PI-20 | A volunteer with a NULL station bypassed the `<>` claim guards | An unassigned volunteer could score any station; the guard fails open when the station is NULL | fixed with `staff_volunteer_station_required` and a `rpc_staff_me` check; Dev A should still change the claim guards to `is distinct from` as defence | Resolved |
| PI-21 | No volunteer account provisioning or password reset path; `admin-teams` covers teams only | The admin cannot onboard staff from the dashboard | approved: `admin-staff` Edge Function owned by Dev B; bulk UI in 1B.6 | Open |
| PI-22 | `rpc_unlock_riddle` is documented as rate-limited but does not use the `rate_limits` table | A short rotating code is brute-forceable | resolved: the RPC bumps `rate_limits` per team and staff; passcode failures return `{error}` so attempts commit; the limit is `game_config` | Resolved |
| PI-23 | No staff RPC returns the rotating passcode, and clients cannot read `events` under RLS | The volunteer app has no way to display its code | resolved: `rpc_staff_passcode` returns the caller's code; the staff app display is 1B.4 | Resolved |
| PI-24 | The demo seed, run book, and pgTAP tests use the static passcode `taskops` | Changing verification breaks the demo and DB tests | resolved: the seed/run book/tests use the rotating staff code; `taskops` is gone | Resolved |
| PI-25 | Staff routing trusts `app_metadata.role`; there is no staff profile RPC | A deactivated staff row still reaches the shell and the volunteer station name is not shown | resolved: `rpc_staff_me` returns the active row/station and a `not_staff` response signs the app out | Resolved |
| PI-26 | Admin accounts are password-only; the earlier architecture mentioned a TOTP seed that is not implemented | A leaked admin password gives full event control | keep the admin password strong and out of the repo; add TOTP before a public/high-risk run if required | Open |
| PI-27 | No meltdown site QR distribution surface | B's P-19/admin print cannot read the generated `meltdown_sites.qr_code`; the demo needs direct DB access | add an additive admin QR-read/print RPC or documented ops DB access before a real event | Open |
| PI-28 | Same-site confirm race returns a raw 23505 | Two simultaneous fixers on one site get a constraint error instead of `site_already_green`; data is safe | re-read the site after locking or map the unique violation | Open |
| PI-29 | One-active-meltdown guard is check-then-insert | Two imposter teams can start two active meltdowns in the same instant, compounding penalties | advisory lock on the event or a partial unique index; requires two simultaneous imposters | Open |
| PI-30 | Tick hardcodes the 8-minute expiry | A configured `meltdown_duration_s` above 480 is cut short | derive the cap from the config or document the spec cap | Open |
| PI-31 | Meltdown audit action names differ | Force-resolve writes `meltdown.resolved`; force-fail `admin.meltdown_failed` | normalize the action names in a later pass | Open |
| PI-32 | No cross-event snapshot regression test | The event-scoped meltdown query is only statically verified | add a second event plus an active meltdown to 015 | Open |
| PI-33 | Zone-cancel deletes any matching sabotage blackout | A second imposter's identical zone set is deleted too | match the sabotage/site set, not only the zone array | Open |
| PI-34 | Meltdown errors fall through the app mapping / config lat-lng validation | `meltdown_active` and `config_not_configured` show generic copy; malformed site coords raise a raw geography error | map the codes and validate the config in a later pass | Open |
