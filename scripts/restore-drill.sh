#!/usr/bin/env bash
# Restore a full Task Ops dump into a blank scratch database and verify it.
#
#   createdb -h 127.0.0.1 -p 54322 -U supabase_admin taskops_restore
#   ALLOW_RESTORE_DRILL=1 ./scripts/restore-drill.sh \
#     backups/taskops-full-*.dump \
#     postgresql://supabase_admin@127.0.0.1:54322/taskops_restore
#
# Set PGPASSWORD for the target role.
#
# The target must be a new, empty database whose name contains "restore" or
# "drill". The role must be able to create schemas/extensions (the local
# supabase_admin role is). Set BACKUP_GPG_PASSPHRASE for an encrypted dump.
set -euo pipefail

dump="${1:-}"
target="${2:-}"

if [ -z "$dump" ] || [ -z "$target" ]; then
  echo "usage: $0 <dump> <target-db-url>" >&2
  exit 2
fi

: "${ALLOW_RESTORE_DRILL:?set ALLOW_RESTORE_DRILL=1 for a restore drill}"

db_name="$(psql "$target" -Atc 'select current_database()')"
case "$db_name" in
  *restore* | *drill*) ;;
  *)
    echo "refusing: target database '$db_name' must contain 'restore' or 'drill'" >&2
    exit 2
    ;;
esac

existing="$(psql "$target" -Atc "select count(*) from information_schema.tables where table_schema not in ('pg_catalog', 'information_schema')")"
if [ "$existing" -ne 0 ]; then
  echo "refusing: target database '$db_name' is not empty" >&2
  exit 2
fi

tmp=""
cleanup() {
  if [ -n "$tmp" ]; then
    rm -f "$tmp"
  fi
}
trap cleanup EXIT

case "$dump" in
  *.gpg)
    : "${BACKUP_GPG_PASSPHRASE:?BACKUP_GPG_PASSPHRASE is required for an encrypted dump}"
    tmp="$(mktemp)"
    gpg --batch --yes --passphrase "$BACKUP_GPG_PASSPHRASE" \
      --decrypt --output "$tmp" "$dump"
    dump="$tmp"
    ;;
esac

pg_restore \
  --dbname="$target" \
  --no-owner \
  --no-privileges \
  "$dump"

psql "$target" -v ON_ERROR_STOP=1 -Atc "
  select 'events=' || count(*) from public.events
  union all select 'teams=' || count(*) from public.teams
  union all select 'users=' || count(*) from auth.users
  union all select 'score_ledger=' || count(*) from public.score_ledger
  union all select 'energy_ledger=' || count(*) from public.energy_ledger;
"

echo "restore drill passed: $db_name"
