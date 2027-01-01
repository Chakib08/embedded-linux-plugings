#!/bin/bash
# Make the SD card image of the built Jetson image, as $HOME/$IMAGE.wic, ready for flash-sd.sh.
# Usage: jetson-sdimage.sh [-w workspace] [package the image must contain]...
# Only files are written: meta-tegra's dosdcard.sh runs in the build container, which has no access to the disks.
set -euo pipefail
LIB="$(dirname "$(readlink -f "$0")")/../../../../yocto/lib/project.sh"
# Installed plugins are in <marketplace>/<plugin>/<version>/, a clone has them side by side
[ -f "$LIB" ] || LIB="$(compgen -G "$(dirname "$(readlink -f "$0")")/../../../../../yocto/*/lib/project.sh" | sort -V | tail -n 1)"
[ -f "$LIB" ] || { echo "Error: the yocto plugin is not installed next to this one" >&2; exit 1; }
# shellcheck source=/dev/null
. "$LIB"

DIR=""
if [ "${1:-}" = "-w" ]; then
    [ $# -ge 2 ] || { echo "-w needs a workspace" >&2; exit 2; }
    DIR="$2"
    shift 2
fi
load_project "$DIR"

DEPLOY="$WORKSPACE/$BUILD_DIR/tmp/deploy/images/$MACHINE"
BASE="$IMAGE-$MACHINE"
SRC="$DEPLOY/$BASE.tegraflash.tar.gz"
OUT="$HOME/$IMAGE.wic"
[ -f "$SRC" ] || project_error "no built image at $SRC"

for pkg in "$@"; do
    awk -v p="$pkg" '$1 == p { found = 1 } END { exit !found }' "$DEPLOY/$BASE.manifest" ||
        project_error "package '$pkg' is not in the image manifest; add it to the image and rebuild"
    echo "Package in image: $pkg"
done

MOUNT="$(docker inspect "$CONTAINER" --format '{{range .Mounts}}{{.Source}}|{{.Destination}}{{"\n"}}{{end}}' |
    awk -F'|' -v src="$WORKSPACE" '$1 == src { print $2; exit }')"
[ -n "$MOUNT" ] || project_error "'$WORKSPACE' is not mounted in container '$CONTAINER'"
docker start "$CONTAINER" >/dev/null

# In the workspace, because the container must see it. A failure leaves the previous image untouched
TMP="$(mktemp -d "$WORKSPACE/.sdimage.XXXXXX")"
trap 'rm -rf "$TMP" "$OUT.tmp"' EXIT
tar -C "$TMP" -xzf "$SRC"
[ -f "$TMP/dosdcard.sh" ] || project_error "the build has no dosdcard.sh: $MACHINE does not start from an SD card"
if ! docker exec -w "$MOUNT/$(basename "$TMP")" "$CONTAINER" ./dosdcard.sh -y > "$TMP/log" 2>&1; then
    tail -n 30 "$TMP/log" >&2
    project_error "making the SD card image failed"
fi
SD="$TMP/$IMAGE.sdcard"
[ -s "$SD" ] || { tail -n 30 "$TMP/log" >&2; project_error "no SD card image was made"; }
docker exec "$CONTAINER" sgdisk --print "$MOUNT/$(basename "$TMP")/$IMAGE.sdcard" | sed -n '/^Number/,$p'

cp --sparse=always "$SD" "$OUT.tmp"
mv "$OUT.tmp" "$OUT"

NAME="$(basename "$(readlink -f "$SRC")" .tegraflash.tar.gz)"
echo "imagename: $NAME"
echo "Built: $(date -r "$SRC" '+%F %T')"
echo "Image $OUT created successfully ($(stat -c %s "$OUT") bytes)."
