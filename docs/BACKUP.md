# Backups and restore drill

**Role:** operations runbook for the event ledger. Backups are the only recovery path on the
Supabase free plan.

## What runs

- `scripts/backup.sh data [dir]` dumps the play tables (ledgers, sessions, claims, reveals,
  positions, shop, loot, sabotage, meltdown, blackouts, outbox) as a custom-format file.
- `scripts/backup.sh full [dir]` dumps the full logical database. It excludes `pg_cron`, `realtime`,
  `storage`, `cron`, and `supabase_migrations`; those are managed by Supabase or recreated by the
  migrations, and excluding them keeps the dump portable.
- If `BACKUP_GPG_PASSPHRASE` is set, the dump is encrypted with AES-256 and the plaintext file is
  removed.
- `.github/workflows/backup.yml` runs on demand and hourly while the repository variable
  `BACKUP_ENABLED` is `true`. The 00:00 UTC run is a full dump; other hours are data dumps.
  Artifacts are retained for 7 days.
- The restore drill restores a **full** dump into a blank scratch database and verifies the row
  counts. It is the Phase 5.6 exit check.

## GitHub setup

Repository secrets:

| Secret | Value |
| --- | --- |
| `SUPABASE_DB_URL` | Supabase **session pooler** URL on port 5432 (IPv4), not the transaction pooler on 6543 |
| `BACKUP_GPG_PASSPHRASE` | Long random passphrase; store it in the password manager |

Repository variable:

| Variable | Value |
| --- | --- |
| `BACKUP_ENABLED` | `true` during the event, `false` afterwards |

The direct `db.<project-ref>.supabase.co` host is IPv6-only and GitHub-hosted runners do not have
IPv6. Use the session pooler connection string from Supabase Dashboard → Project Settings →
Database:

```text
postgresql://postgres.<project-ref>:<URL-ENCODED-PASSWORD>@aws-0-<region>.pooler.supabase.com:5432/postgres?sslmode=require
```

The username is `postgres.<project-ref>`, not just `postgres`. Do not use the transaction pooler on
port 6543; `pg_dump` needs a session connection. Paste the URI as one line without a trailing
newline; a newline becomes part of the database name and produces
`database "postgres\n" does not exist`. The backup script strips CR/LF and surrounding whitespace,
but keep the secret clean.

The database role must be able to read the schema and data for `pg_dump`. The restore drill needs a
role that can create schemas and extensions; the local `supabase_admin` role is a superuser.

## Local backup

```sh
export SUPABASE_DB_URL='postgresql://postgres@127.0.0.1:54322/postgres'
export PGPASSWORD='<local-password>'
export BACKUP_GPG_PASSPHRASE='...'   # optional locally
./scripts/backup.sh full backups
./scripts/backup.sh data backups
```

The local Supabase password comes from `supabase status`; do not commit it.

`pg_dump`/`pg_restore` must be version 17 to match the server. On Windows they are under
`C:\Program Files\PostgreSQL\17\bin`.

## Restore drill

The drill is destructive to the target. It refuses a database whose name does not contain
`restore` or `drill`, and refuses a non-empty database. `ALLOW_RESTORE_DRILL=1` is required.

Local Supabase stack:

```sh
export PGPASSWORD='<local-password>'
createdb -h 127.0.0.1 -p 54322 -U supabase_admin taskops_restore

ALLOW_RESTORE_DRILL=1 ./scripts/restore-drill.sh \
  backups/taskops-full-*.dump \
  postgresql://supabase_admin@127.0.0.1:54322/taskops_restore

dropdb -h 127.0.0.1 -p 54322 -U supabase_admin --if-exists taskops_restore
```

The script prints `events`, `teams`, `users`, `score_ledger`, and `energy_ledger` counts and exits
non-zero if the restore or a query fails. An encrypted dump needs `BACKUP_GPG_PASSPHRASE`; the
script decrypts it to a temporary file and removes it.

Run the drill before the event and after any schema change. The CI version skips the remote dump
and runs entirely on a local Supabase stack:

```sh
gh workflow run backup.yml -f restore_drill=true
```

During play, check that the hourly artifact exists; after the event, take a full dump before
archiving.

## After the event

1. Take a final full dump with `./scripts/backup.sh full backups` and keep the artifact.
2. Call `rpc_admin_archive_event(event_id, event_name)` as an admin. It stores the event, standings,
   config, ledgers, sessions, claims, shop/loot/radar, sabotage/meltdown, and blackout data in
   `event_archives`, then deletes the play rows. The event, teams, tasks, zones, stations, staff,
   config, and audit log remain.
3. Read the stored snapshot with `rpc_admin_event_archive(event_id)` for the standings export.
   The call is idempotent; a second call returns the existing archive without deleting anything.

The archive RPC requires the event phase to be `frozen` or `published` and the confirmation string
to match the event name exactly.

## Real recovery

Restore a full dump into a blank Postgres 17 database that has the Supabase extensions available
(PostGIS and pgcrypto), using a superuser/owner role. The dump includes the `public`, `auth`, and
`extensions` schemas; do not restore it over a live database. The dump excludes `pg_cron`, so
recreate the `taskops-*` cron jobs from the migrations after a real restore. The local drill proves
the dump is complete and restorable; a production recovery still needs the event runbook and the
operator's approval.
