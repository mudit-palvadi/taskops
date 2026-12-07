#!/usr/bin/env bash
# Compares the migration versions recorded on the linked Supabase project with
# the files in supabase/migrations. Run from the repository root.
#
#   SUPABASE_DB_URL="postgresql://..." scripts/check-migration-drift.sh
#   SUPABASE_DB_URL="postgresql://..." scripts/check-migration-drift.sh --strict
#
# Without --strict, a remote row that has no local file is reported but does
# not fail; this covers a direct SQL apply or a migration merged on another
# branch. A local migration that is missing remotely always fails.
# The URL must be the session pooler (port 5432) or direct database URL, not
# the transaction pooler.
set -euo pipefail

strict=false
if [[ "${1:-}" == "--strict" ]]; then
  strict=true
fi

if [[ -z "${SUPABASE_DB_URL:-}" ]]; then
  echo "SUPABASE_DB_URL is not set" >&2
  exit 2
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

psql "$SUPABASE_DB_URL" -Atc \
  "select version from supabase_migrations.schema_migrations order by version" \
  > "$work/remote"

find supabase/migrations -maxdepth 1 -name '*.sql' -printf '%f\n' \
  | sed 's/_.*//' \
  | sort -u \
  > "$work/local"

comm -23 "$work/local" "$work/remote" > "$work/missing"
comm -13 "$work/local" "$work/remote" > "$work/extra"

if [[ -s "$work/missing" ]]; then
  echo "These repo migrations are not recorded on the remote project:" >&2
  sed 's/^/  /' "$work/missing" >&2
  echo "Apply them or repair supabase_migrations.schema_migrations." >&2
  exit 1
fi

if [[ -s "$work/extra" ]]; then
  echo "The remote project has migrations with no local file:"
  sed 's/^/  /' "$work/extra"
  if $strict; then
    echo "Strict mode: reconcile the remote history before releasing." >&2
    exit 1
  fi
fi

echo "Every repo migration is applied remotely."
