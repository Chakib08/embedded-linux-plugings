#!/bin/bash
# Wait until the board answers over SSH, then print its running image and uptime.
# Usage: wait-board.sh [-w workspace] [--reflashed] [timeout seconds]
set -euo pipefail
. "$(dirname "$(readlink -f "$0")")/../../../lib/project.sh"

REFLASHED=0 DIR=""
while [[ "${1:-}" == -* ]]; do
    case "$1" in
        -w) [ $# -ge 2 ] || { echo "-w needs a workspace" >&2; exit 2; }; DIR="$2"; shift ;;
        --reflashed) REFLASHED=1 ;;
        *) echo "Unknown option $1" >&2; exit 2 ;;
    esac
    shift
done
load_project "$DIR"
TIMEOUT="${1:-240}"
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
        "$IMAGE_NAME_COMMAND; uptime" 2>&1)"; then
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
