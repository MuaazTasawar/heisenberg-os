#!/bin/sh
# Updates the production stack without downtime: builds the images, then replaces one service at a
# time. New copies start next to the old ones; only when they are healthy are the old ones stopped.
# When they are not, they are removed and the old ones keep serving.
#
#   git pull && ./scripts/deploy.sh
#
# Old and new code run side by side for a moment, on the same database. So a migration may add things,
# but dropping or renaming something the old code uses has to wait for the release after.
set -eu
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1 # Git Bash on Windows would rewrite the paths inside the containers

dc() { docker compose -f docker-compose.yml -f docker-compose.prod.yml ${HOS_COMPOSE_EXTRA:-} "$@"; }

roll() {
  service=$1
  old=$(dc ps -q "$service")
  if [ -z "$old" ]; then
    dc up -d --no-deps --wait "$service"
    return
  fi
  count=$(echo "$old" | wc -l)
  echo "==> $service: starting $count new next to $count old"
  if ! dc up -d --no-deps --no-recreate --no-build --scale "$service=$((count * 2))" --wait --wait-timeout 180 "$service"; then
    echo "==> $service: the new version is not healthy. Its last log lines:" >&2
    for id in $(dc ps -aq "$service"); do
      case "$old" in *"$id"*) continue ;; esac
      docker logs --tail 30 "$id" >&2 || true
      docker rm -f "$id" > /dev/null
    done
    echo "==> $service: rolled back, the old version keeps running" >&2
    exit 1
  fi
  sleep 5 # Caddy asks Docker for the current copies every 2 seconds
  for id in $old; do
    docker stop --time 40 "$id" > /dev/null
    docker rm "$id" > /dev/null
  done
  echo "==> $service: done"
}

dc build
dc up -d --no-deps --no-recreate --wait postgres
for service in ml-service backend web; do roll "$service"; done
# Everything else (Caddy, monitoring) is only recreated when its compose settings changed...
dc up -d --no-build --wait
# ...so make it read its configuration files again, without dropping connections.
dc exec -T caddy caddy reload --config /etc/caddy/Caddyfile --address unix//config/admin.sock
if [ -n "$(dc --profile monitoring ps -q prometheus)" ]; then dc --profile monitoring kill -s HUP prometheus; fi
# The images this deploy replaced (only this project's).
docker image prune -f --filter "label=com.docker.compose.project=${COMPOSE_PROJECT_NAME:-heisenberg-os-stack}" > /dev/null
echo "==> deployed"
