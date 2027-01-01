#!/bin/bash
# Copy the built image of a workspace to $HOME and decompress it, ready to flash.
# Usage: yocto-image.sh [-w workspace] [package the image must contain]...
set -euo pipefail
. "$(dirname "$(readlink -f "$0")")/../../../lib/project.sh"

DIR=""
if [ "${1:-}" = "-w" ]; then
    [ $# -ge 2 ] || { echo "-w needs a workspace" >&2; exit 2; }
    DIR="$2"
    shift 2
fi
load_project "$DIR"

DEPLOY="$WORKSPACE/$BUILD_DIR/tmp/deploy/images/$MACHINE"
# Releases since scarthgap put ".rootfs" in the name of the link
BASE="$IMAGE-$MACHINE.rootfs"
[ -f "$DEPLOY/$BASE.wic.bz2" ] || BASE="$IMAGE-$MACHINE"
SRC="$DEPLOY/$BASE.wic.bz2"
OUT_BZ2="$HOME/$IMAGE-$MACHINE.wic.bz2"
OUT_WIC="$HOME/$IMAGE.wic"

if [ ! -f "$SRC" ]; then
    echo "Error: no built image at $SRC" >&2
    exit 1
fi

for pkg in "$@"; do
    if ! awk -v p="$pkg" '$1 == p { found = 1 } END { exit !found }' "$DEPLOY/$BASE.manifest"; then
        echo "Error: package '$pkg' is not in the image manifest; add it to the image and rebuild." >&2
        exit 1
    fi
    echo "Package in image: $pkg"
done

# Work on temporary files so a failure leaves the previous image untouched
trap 'rm -f "$OUT_BZ2.tmp" "$OUT_WIC.tmp"' EXIT
cp "$SRC" "$OUT_BZ2.tmp"
bzip2 -dc "$OUT_BZ2.tmp" > "$OUT_WIC.tmp"
mv "$OUT_BZ2.tmp" "$OUT_BZ2"
mv "$OUT_WIC.tmp" "$OUT_WIC"

NAME="$(basename "$(readlink -f "$SRC")" .wic.bz2)"
echo "imagename: ${NAME%.rootfs}"
echo "Built: $(date -r "$SRC" '+%F %T')"
echo "Image $OUT_WIC created successfully ($(stat -c %s "$OUT_WIC") bytes)."
