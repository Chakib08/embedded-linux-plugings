#!/bin/bash
# Run bitbake (or, with --shell, any command) in the RDK-B build environment of the Docker container.
set -euo pipefail

WORKSPACE="${RDKB_WORKSPACE:-$HOME/rdkb-dev}"
CONTAINER="${RDKB_CONTAINER:-rdkb-env}"
MACHINE="${MACHINE:-raspberrypi4-rdk-broadband}"
LOG_DIR="${RDKB_LOG_DIR:-$HOME/.cache/rdkb/logs}"

if [ $# -eq 0 ]; then
    echo "Usage: $0 <bitbake arguments> | --shell '<command>'" >&2
    exit 2
fi

if [ "$1" = "--shell" ]; then
    [ $# -eq 2 ] || { echo "--shell takes exactly one quoted command" >&2; exit 2; }
    COMMAND="$2"
else
    COMMAND="bitbake$(printf ' %q' "$@")"
fi

if ! docker inspect "$CONTAINER" >/dev/null 2>&1; then
    echo "Container '$CONTAINER' not found: create it first (see the rdkb-fetch-build skill)." >&2
    exit 1
fi

# Where the workspace is mounted inside the container
WORKSPACE="$(realpath "$WORKSPACE")"
MOUNT="$(docker inspect "$CONTAINER" \
    --format '{{range .Mounts}}{{.Source}}|{{.Destination}}{{"\n"}}{{end}}' |
    awk -F'|' -v src="$WORKSPACE" '$1 == src { print $2; exit }')"
if [ -z "$MOUNT" ]; then
    echo "'$WORKSPACE' is not mounted in container '$CONTAINER'." >&2
    exit 1
fi

mkdir -p "$LOG_DIR"
exec 9>"$LOG_DIR/build.lock"
if ! flock -n 9; then
    echo "Another build is already running. Wait for it to finish." >&2
    exit 1
fi

docker start "$CONTAINER" >/dev/null
LOG="$LOG_DIR/$(date +%Y%m%d-%H%M%S)-$$.log"
echo "Running: $COMMAND"
echo "Log: $LOG"

RC=0
docker exec -e MACHINE="$MACHINE" -e RDKB_COMMAND="$COMMAND" -w "$MOUNT" "$CONTAINER" bash -c '
    source meta-custom-rdkb/setup-environment >/tmp/rdkb-setup.log 2>&1 ||
        { cat /tmp/rdkb-setup.log; echo "ERROR: setup-environment failed"; exit 1; }
    set -o pipefail
    eval "$RDKB_COMMAND"
' >"$LOG" 2>&1 || RC=$?

if [ "$RC" -eq 0 ]; then
    WARNINGS="$(grep -c '^WARNING:' "$LOG" || true)"
    if [ "$WARNINGS" -gt 0 ]; then
        echo "$WARNINGS warnings, last 15 shown. For your recipe: grep '^WARNING:.*<recipe>' $LOG"
        grep '^WARNING:' "$LOG" | tail -n 15
    fi
    tail -n 40 "$LOG" | grep -vE '^(NOTE: (Running|recipe)|WARNING:)' || true
else
    grep -nE '^ERROR|error:|Exception|FAILED' "$LOG" | head -n 40 || true
    echo "--- end of log ---"
    tail -n 30 "$LOG"
fi
echo "Exit code: $RC (full log: $LOG)"
exit "$RC"
