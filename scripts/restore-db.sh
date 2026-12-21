#!/bin/sh
# Replaces the game database of the running stack with a backup made by backup-db.sh.
# EVERYTHING in the current database is lost, so it only runs with --yes.
#
#   ./scripts/restore-db.sh backups/heisenberg-20261220T030000Z.dump --yes
set -eu

CONTAINER="${HOS_PG_CONTAINER:-hos-postgres}"
API_CONTAINER="${HOS_API_CONTAINER:-hos-backend}"
file="${1:-}"

if [ -z "$file" ] || [ ! -f "$file" ]; then
  echo "usage: $0 <backup file> --yes" >&2
  exit 1
fi
if [ "${2:-}" != "--yes" ]; then
  echo "This replaces the whole database in $CONTAINER. Run it again with --yes to go ahead." >&2
  exit 1
fi

# Refuse a damaged file before anything is touched.
docker exec -i "$CONTAINER" pg_restore --list < "$file" > /dev/null

docker stop "$API_CONTAINER" > /dev/null
trap 'docker start "$API_CONTAINER" > /dev/null' EXIT
# One transaction: if anything fails, the database stays as it was.
docker exec -i "$CONTAINER" sh -c \
  'exec pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists --no-owner --single-transaction' < "$file"
echo "restored $file"
