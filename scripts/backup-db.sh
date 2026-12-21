#!/bin/sh
# Saves the game database of the running stack to backups/ (git-ignored).
#
#   ./scripts/backup-db.sh            writes backups/heisenberg-<date>.dump
#   KEEP=14 ./scripts/backup-db.sh    ...and keeps only the newest 14 backups
#
# Every night at 03:00, with cron:
#   0 3 * * * cd /srv/heisenberg-os && KEEP=14 ./scripts/backup-db.sh
set -eu

CONTAINER="${HOS_PG_CONTAINER:-hos-postgres}"
cd "$(dirname "$0")/.."
mkdir -p backups
umask 077

file="backups/heisenberg-$(date -u +%Y%m%dT%H%M%SZ).dump"
# Write to a temporary name first, so a failed backup never looks like a good one.
trap 'rm -f "$file.partial"' EXIT
docker exec "$CONTAINER" sh -c 'exec pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --format=custom' > "$file.partial"
docker exec -i "$CONTAINER" pg_restore --list < "$file.partial" > /dev/null
mv "$file.partial" "$file"
echo "saved $file"

if [ -n "${KEEP:-}" ]; then
  case "$KEEP" in *[!0-9]* | 0) echo "KEEP must be a positive number" >&2; exit 1 ;; esac
  ls -1 backups/heisenberg-*.dump | sort -r | tail -n "+$((KEEP + 1))" | while IFS= read -r old; do
    rm -- "$old"
    echo "removed $old"
  done
fi
