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
