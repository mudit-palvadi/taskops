# Task Ops 5

An app-driven campus treasure hunt with a hexagonal zone map, riddles, lootboxes, and sabotage.

**Status:** Phase 1 in progress. Phase 0 core is complete except Gate 0 sign-off (0.14). The player
loop, shop, sabotage, meltdown, staff passcode, staff auth, and the Mapbox map foundation are
implemented; PR #32 is merged and the manual tile/device check remains. Volunteer claim scoring
and the admin phase/passcode/claim core are implemented on `b/staff-claims`; the admin live map,
staff/station management, and team registration UI remain.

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
