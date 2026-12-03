#!/usr/bin/env bash
# Dump the Task Ops database. Requires pg_dump 17 and SUPABASE_DB_URL.
#
#   ./scripts/backup.sh data [output-dir]   # hourly play-data dump
#   ./scripts/backup.sh full [output-dir]   # nightly full logical dump
#
# Set BACKUP_GPG_PASSPHRASE to encrypt the dump with AES-256. The dump is
# removed after encryption. Never commit a dump or the passphrase.
set -euo pipefail

mode="${1:-data}"
out_dir="${2:-backups}"

: "${SUPABASE_DB_URL:?SUPABASE_DB_URL is required}"

case "$mode" in
  data | full) ;;
  *)
    echo "usage: $0 <data|full> [output-dir]" >&2
    exit 2
    ;;
esac

mkdir -p "$out_dir"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
out="$out_dir/taskops-${mode}-${stamp}.dump"

common=(
  --dbname="$SUPABASE_DB_URL"
  --format=custom
  --no-owner
  --no-privileges
  --file="$out"
)

if [ "$mode" = "full" ]; then
  # pg_cron, realtime, storage, and the migration ledger are managed by
  # Supabase/migrations; excluding them makes the dump portable and keeps the
  # restore drill free of cluster-specific extensions.
  pg_dump "${common[@]}" \
    --exclude-extension=pg_cron \
    --exclude-schema=realtime \
    --exclude-schema=storage \
    --exclude-schema=cron \
    --exclude-schema=supabase_migrations
else
  tables=(
    public.score_ledger
    public.energy_ledger
    public.riddle_sessions
    public.riddle_intervals
    public.checkins
    public.finish_claims
    public.task_reveals
    public.positions
    public.shop_purchases
    public.item_uses
    public.team_items
    public.lootboxes
    public.lootbox_claims
    public.radar_scans
    public.sabotages
    public.meltdowns
    public.meltdown_sites
    public.meltdown_fixes
    public.zone_blackouts
    public.broadcast_outbox
  )
  table_args=()
  for table in "${tables[@]}"; do
    table_args+=(--table="$table")
  done
  pg_dump "${common[@]}" --data-only "${table_args[@]}"
fi

if [ -n "${BACKUP_GPG_PASSPHRASE:-}" ]; then
  command -v gpg >/dev/null 2>&1 || {
    echo "gpg is required when BACKUP_GPG_PASSPHRASE is set" >&2
    exit 1
  }
  gpg --batch --yes --passphrase "$BACKUP_GPG_PASSPHRASE" \
    --symmetric --cipher-algo AES256 --output "$out.gpg" "$out"
  rm -f "$out"
  out="$out.gpg"
fi

echo "$out"
