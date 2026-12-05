# Task Ops 5

An app-driven campus treasure hunt with named zones, riddles, lootboxes, and sabotage.

**Status:** Phase 1 in progress. Phase 0 core is complete except Gate 0 sign-off (0.14). PR #42 is
merged: the player map is centered and bounded to VIT Chennai, the demo uses 17 named POI zones
instead of the hex grid, and the player-to-volunteer score loop is verified end to end (passcode
pause, claim QR, volunteer scoring, auto-close, home/leaderboard). Still open: 1B.2 marker checks,
1B.3 meltdown map/site scan, 1B.5 admin live map, 1B.6 staff/station management, 1B.7 team
registration, radar overlay, lootboxes, gates, staff web deploy, and the admin console.

## Docs

| File | Role |
| --- | --- |
| `docs/PRD.md` | product spec, numbers, participant screen requirements |
| `docs/ARCHITECTURE.md` | system structure, data model, flows |
| `docs/Phases.md` | phase and sub-phase plan |
| `docs/Memory.md` | progress log, read this first |
| `docs/POTENTIAL_ISSUES.md` | risk list |
| `docs/Rules.md` | how work must be done |
| `docs/PRIVACY_POLICY.md` | public privacy policy: data collected, visibility, retention, rights |
| `split.md` | temporary parallel-work agreement |

## Stack

Flutter (two apps) · Supabase Free with PostGIS · Mapbox · Cloudflare Pages · GitHub Actions.
Build and run cost must remain $0.
