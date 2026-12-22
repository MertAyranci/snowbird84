#!/bin/sh
# Starts Nakama and Caddy. Needs DATABASE_URL and SECRET (any long random text).
set -e
: "${DATABASE_URL:?Set DATABASE_URL}" "${SECRET:?Set SECRET}"
export GOGC="${GOGC:-300}" GOMEMLIMIT="${GOMEMLIMIT:-380MiB}"
DIR="${GAME_DIR:-/game}"; NAKAMA="${NAKAMA:-/nakama/nakama}"
DB="${DATABASE_URL#*://}"
key() { printf '%s:%s' "$1" "$SECRET" | sha256sum | cut -c1-64; }
"$NAKAMA" migrate up --database.address "$DB" --logger.level WARN
"$NAKAMA" --name snowbird --database.address "$DB" --database.max_open_conns 20 --logger.level "${LOG_LEVEL:-WARN}" \
  --runtime.path "$DIR/modules" --runtime.js_entrypoint index.js --runtime.js_min_count 2 --runtime.js_max_count 8 \
  --socket.address 127.0.0.1 --socket.port 7350 --socket.server_key snowbird --console.address 127.0.0.1 \
  --console.username admin --console.password "$(key console)" --console.signing_key "$(key signing)" \
  --session.encryption_key "$(key session)" --session.refresh_encryption_key "$(key refresh)" --runtime.http_key "$(key http)" \
  --session.token_expiry_sec 86400 --session.refresh_token_expiry_sec 5184000 --shutdown_grace_sec 5 &
N=$!
caddy run --config "$DIR/Caddyfile" --adapter caddyfile &
W=$!
trap 'kill -TERM $N 2>/dev/null' TERM INT
wait $N || true
wait $N 2>/dev/null || true
kill $W 2>/dev/null || true
