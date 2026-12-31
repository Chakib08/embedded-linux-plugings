#!/bin/bash
# Wait until the board answers over SSH. Usage: wait-board.sh [--reflashed] [target] [timeout seconds]
set -euo pipefail

REFLASHED=0
if [ "${1:-}" = "--reflashed" ]; then
    REFLASHED=1
    shift
fi
TARGET="${1:-rpi-rdkb}"
TIMEOUT="${2:-240}"
MCP_CONTAINER="${MISC_MCP_CONTAINER:-misc-mcp}"

if [ "$REFLASHED" -eq 1 ]; then
    HOST="$(ssh -G "$TARGET" | awk '$1 == "hostname" { print $2 }')"
    PORT="$(ssh -G "$TARGET" | awk '$1 == "port" { print $2 }')"
    [ "$PORT" = "22" ] || HOST="[$HOST]:$PORT"
    # The board has just been reflashed, so its old host key is obsolete
    [ ! -f ~/.ssh/known_hosts ] || ssh-keygen -R "$HOST" >/dev/null 2>&1 || true
    if [ -n "$(docker ps -q --filter "name=^${MCP_CONTAINER}$")" ]; then
        docker exec "$MCP_CONTAINER" ssh-keygen -R "$HOST" -f /data/known_hosts >/dev/null 2>&1 || true
    fi
fi

END=$((SECONDS + TIMEOUT))
while [ "$SECONDS" -lt "$END" ]; do
    if OUT="$(ssh -o BatchMode=yes -o ConnectTimeout=4 -o StrictHostKeyChecking=accept-new "$TARGET" \
        'cat /version.txt | head -n 1; uptime' 2>&1)"; then
        echo "$OUT"
        exit 0
    fi
    if grep -q 'HOST IDENTIFICATION HAS CHANGED' <<<"$OUT"; then
        echo "Host key of $TARGET changed. Use --reflashed only if the board was just reflashed." >&2
        exit 1
    fi
    sleep 4
done
echo "No SSH answer from $TARGET after ${TIMEOUT}s. Last error: $OUT" >&2
exit 1
