#!/bin/bash
# Copy the built RDK-B image to $HOME and decompress it, ready for flash-rdk.sh.
# Usage: rdk-image.sh [package the image must contain]...
set -euo pipefail

MACHINE="${MACHINE:-raspberrypi4-rdk-broadband}"
DEPLOY="${RDKB_WORKSPACE:-$HOME/rdkb-dev}/build-$MACHINE/tmp/deploy/images/$MACHINE"
BASE="rdk-generic-broadband-image-$MACHINE"
SRC="$DEPLOY/$BASE.wic.bz2"
OUT_BZ2="$HOME/$BASE.wic.bz2"
OUT_WIC="$HOME/rdk-generic-broadband-image.wic"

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

REAL="$(basename "$(readlink -f "$SRC")")"
echo "imagename: ${REAL%.rootfs.wic.bz2}"
echo "Built: $(date -r "$SRC" '+%F %T')"
echo "Image $OUT_WIC created successfully ($(stat -c %s "$OUT_WIC") bytes)."
