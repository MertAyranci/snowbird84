#!/bin/bash
# Starts PostgreSQL and Nakama for local development. Needs postgresql and a nakama binary (NAKAMA=path).
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; DEV="$ROOT/.dev"; NAKAMA="${NAKAMA:-nakama}"; PGBIN="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"
mkdir -p "$DEV/data"
if [ ! -d /tmp/snowbird-pg ]; then
  mkdir -p /tmp/snowbird-pg; [ "$(id -u)" = 0 ] && chown postgres /tmp/snowbird-pg && AS="runuser -u postgres --"
  $AS "$PGBIN/initdb" -D /tmp/snowbird-pg -A trust -U postgres >/dev/null
fi
[ "$(id -u)" = 0 ] && AS="runuser -u postgres --"
$AS "$PGBIN/pg_ctl" -D /tmp/snowbird-pg status >/dev/null || $AS "$PGBIN/pg_ctl" -D /tmp/snowbird-pg -o "-p 5433 -k /tmp" -l /tmp/snowbird-pg/log -w start >/dev/null
(cd "$ROOT/server" && node build.mjs)
DB="postgres@127.0.0.1:5433/nakama"
"$NAKAMA" migrate up --database.address "$DB" >/dev/null 2>&1
exec "$NAKAMA" --name dev --database.address "$DB" --logger.level INFO --session.token_expiry_sec 86400 \
  --runtime.path "$ROOT/server/build" --runtime.js_entrypoint index.js --socket.port "${PORT:-7350}" --socket.server_key snowbird --runtime.env "GROW_SPEED=${GROW_SPEED:-1}"
