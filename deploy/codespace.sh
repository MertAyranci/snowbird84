#!/bin/bash
# Starts the game in a GitHub Codespace, makes its port public and prints the link to share.
cd "$(dirname "$0")/.."
mkdir -p .dev; [ -s .dev/secret ] || (umask 077; openssl rand -hex 32 > .dev/secret)
export SECRET="$(cat .dev/secret)"
echo "Starting Snowbird '84. The first start takes a few minutes."
until docker info >/dev/null 2>&1; do sleep 1; done
docker compose -f deploy/compose.yml up -d --build || { echo; echo "The game did not start. Copy the lines above and send them to Claude."; exit 1; }
for _ in $(seq 120); do curl -sf 127.0.0.1:10000/healthcheck >/dev/null && UP=1 && break; sleep 1; done
[ -n "$UP" ] || { docker compose -f deploy/compose.yml logs --tail 30 game; echo "The game did not answer. Copy the lines above and send them to Claude."; exit 1; }
[ -n "$CODESPACE_NAME" ] || { echo "Running at http://127.0.0.1:10000"; exit 0; }
LINK="https://$CODESPACE_NAME-10000.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}"
PUBLIC=
for _ in 1 2 3 4 5 6; do # the port can take a few seconds to register after the codespace opens
  gh codespace ports visibility 10000:public -c "$CODESPACE_NAME" >/dev/null 2>&1; sleep 2
  gh codespace ports -c "$CODESPACE_NAME" --json sourcePort,visibility -q '.[] | select(.sourcePort == 10000) | .visibility' 2>/dev/null | grep -qx public && PUBLIC=1 && break; sleep 3
done
echo; echo "=============================================================="
if [ -n "$PUBLIC" ]; then echo "Share this link with your friends:"
else echo "One step left: open the PORTS tab, right-click port 10000,"; echo "choose Port Visibility > Public. Then share this link:"; fi
echo; echo "    $LINK"; echo
echo "The game runs while this codespace is running."
echo "=============================================================="
