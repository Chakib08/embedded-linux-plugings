#!/bin/bash
# Run bitbake (or, with --shell, any command) in the build environment of a workspace, inside its Docker container.
# Usage: yocto-bitbake.sh [-w workspace] <bitbake arguments> | --shell '<command>'
set -euo pipefail
. "$(dirname "$(readlink -f "$0")")/../../../lib/project.sh"

DIR=""
if [ "${1:-}" = "-w" ]; then
    [ $# -ge 2 ] || { echo "-w needs a workspace" >&2; exit 2; }
    DIR="$2"
    shift 2
fi
if [ $# -eq 0 ]; then
    echo "Usage: $0 [-w workspace] <bitbake arguments> | --shell '<command>'" >&2
    exit 2
fi
if [ "$1" = "--shell" ]; then
    [ $# -eq 2 ] || { echo "--shell takes exactly one quoted command" >&2; exit 2; }
    COMMAND="$2"
else
    COMMAND="bitbake$(printf ' %q' "$@")"
fi
load_project "$DIR"
LOG_DIR="${YOCTO_LOG_DIR:-$HOME/.cache/yocto/logs}"

if ! docker inspect "$CONTAINER" >/dev/null 2>&1; then
    echo "Container '$CONTAINER' not found: create it first (see the yocto-fetch-build skill)." >&2
    exit 1
fi

# Where the workspace is mounted inside the container
MOUNT="$(docker inspect "$CONTAINER" \
    --format '{{range .Mounts}}{{.Source}}|{{.Destination}}{{"\n"}}{{end}}' |
    awk -F'|' -v src="$WORKSPACE" '$1 == src { print $2; exit }')"
if [ -z "$MOUNT" ]; then
    echo "'$WORKSPACE' is not mounted in container '$CONTAINER'." >&2
    exit 1
fi

# One build at a time on this computer, whatever the project: two would run out of memory
mkdir -p "$LOG_DIR"
exec 9>"$LOG_DIR/build.lock"
if ! flock -n 9; then
    echo "Another build is already running. Wait for it to finish." >&2
    exit 1
fi

docker start "$CONTAINER" >/dev/null
LOG="$LOG_DIR/$PROJECT-$(date +%Y%m%d-%H%M%S)-$$.log"
echo "Project: $PROJECT ($WORKSPACE)"
echo "Running: $COMMAND"
echo "Log: $LOG"

RC=0
docker exec -e MACHINE="$MACHINE" -e YOCTO_SETUP="$SETUP" -e YOCTO_COMMAND="$COMMAND" -w "$MOUNT" "$CONTAINER" bash -c '
    source "$YOCTO_SETUP" >/tmp/yocto-setup.log 2>&1 ||
        { cat /tmp/yocto-setup.log; echo "ERROR: $YOCTO_SETUP failed"; exit 1; }
    set -o pipefail
    eval "$YOCTO_COMMAND"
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
