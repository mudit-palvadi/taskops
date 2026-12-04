# Task Ops 5 — Working Rules

**Role:** how work in this repository must be done. Applies to humans and AI equally.
**Status:** active.
**Product spec:** `PRD.md` · **Structure:** `ARCHITECTURE.md` · **Plan:** `Phases.md` · **Progress:** `Memory.md`

---

## 1. Start every task with Memory

1. Read `Memory.md` first. It is the current state.
2. Read only the doc that owns the fact you are about to change.
3. If a doc and the code disagree, fix the doc to match the code.
4. If two docs disagree and the code does not settle it, stop and ask. Do not pick one.

## 2. Never invent a number

- Every product number lives in `PRD.md` §6. If a value is not there and not in that table, it is
  undecided.
- Do not seed a placeholder value into code, config, tests, or docs. Ask, or leave the field
  explicitly unset.
- Do not round a range into a single number.

## 3. The server owns the game

- Clients never write game state. Every mutation is a `security definer` RPC.
- Points and energy are append-only ledgers. Never `UPDATE teams SET points = ...`.
- The server clock is authoritative. Never trust a device clock, a local counter, or a client
  timestamp for scoring.
- Idempotency is mandatory: every mutating RPC takes a client-generated ULID and returns the same
  result on retry.
- One award per team per task is enforced by `unique(team_id, task_id)`, not by UI logic.

## 4. Security boundaries

- RLS is enabled on every table and defaults to deny. A new table ships with `enable row level
  security` in its own migration; the baseline loop is not repeated.
- The Supabase publishable key (`sb_publishable_...`, legacy anon) is public. It must never be
  treated as a secret, and it must never be the only check in front of a mutation.
- The secret key (`sb_secret_...`, legacy `service_role`) never ships to a client. Admin-only
  operations go through an Edge Function that verifies the caller's admin JWT.
- No secret in the repository. Mapbox tokens and keystores are injected at build time or stored
  outside the repo, and rotated after each event.

## 5. Cost is a hard constraint

- Build cost and run cost must stay $0.
- No paid tier, trial, billing account, or metered vendor where overage can produce an invoice.
- A new dependency that needs a payment method is rejected, not "temporarily accepted".
- Assets ship in the APK; do not introduce a CDN or storage bill.

## 6. Scope

- Implement what `PRD.md` says and nothing more. New behaviour is a PRD change first.
- When a rule is undecided, implement the mechanism but leave the value unset. Do not encode a
  guess as a default.
- Keep product rules in `game_config`, not in Dart constants or SQL literals.

## 7. Code

- Flutter: `flutter_bloc` for state, `go_router` for navigation, `drift` for local cache.
- The toolchain is pinned to **Flutter 3.47.8** locally and in CI. Upgrading Flutter is a separate
  change, because newer releases deprecate `package:flutter/material.dart` in favour of
  `material_ui` and would fail analysis across both apps.
- Formatting and analysis must pass before a change is done:
  `flutter analyze`, `dart format --set-exit-if-changed .`, and the unit tests.
- Domain logic (scoring, intervals, hex math) is pure Dart with no Flutter or network imports, and
  is unit-tested.
- SQL lives in versioned migrations. Test locally with `supabase start` before applying remotely.
- Every migration that adds a table adds its RLS policies and its indexes.
- No `SELECT *` in RPCs that return rows to a client; name the columns.

## 7a. Testing

- **TDD applies to the Flutter app.** Write the failing cubit or widget test first, then the
  implementation, then watch it pass.
- **Database tests are regression tests, not TDD.** Write or update `pgTAP` with the migration and
  keep `supabase test db` green. They are the only check on the ledger, uniqueness rules, and RLS;
  the app cannot see those. They do not have to be written before the SQL.

## 8. Docs

- Update `Memory.md` after every change, including small ones. One dated latest-change line at the
  top of the log.
- Update only the doc that owns the fact:
  `PRD` for product behaviour or numbers, `Rules` for working rules, `ARCHITECTURE` for structure,
  `Phases` for plan status, `POTENTIAL_ISSUES` for risks.
- Do not copy a fact into a second doc. Cite the owner instead.
- Do not record commit hashes, test counts, or implementation notes in `Phases.md`.

## 9. Branch and review

- One branch per phase or sub-phase: `a/<topic>` for Dev A, `b/<topic>` for Dev B. Never commit a
  feature directly to `main`.
- Commit in human-reviewable chunks. Each commit should build and pass the tests that exist at that
  point; split a sub-phase before it becomes one enormous diff.
- The tests for the sub-phase ship in the same branch. The player workflow runs `flutter test`; the
  database suite runs with `supabase test db`. A branch is not ready while either is red.
- Push the branch, open a PR, review the diff and the green CI run, then merge. Delete the branch
  after merging.
- A PR that changes `split.md` or a frozen payload needs both developers to agree before merge.

## 10. Distribution

- Participants install a sideloaded APK from GitHub Releases. No store listing, no store fee.
- One signing keystore for the project. It is backed up offline in two locations; losing it forces
  every phone to uninstall and reinstall.
- Version tags produce the APK, the admin web deploy, and the printed QR poster together.

## 11. Definition of done

A change is done when:

1. It matches `PRD.md` and does not implement an open value.
2. It is covered by the relevant unit or database test.
3. `flutter analyze` and the test suite pass.
4. RLS and idempotency are verified for any new RPC.
5. The owning doc is updated and `Memory.md` has a new latest-change line.
