#!/bin/bash
# Flash the RDK-B image to an SD card. Usage: flash-rdk.sh [--yes] [device] [image]
#   --yes  skip the confirmation prompt; the device must then be given explicitly
# Runs without sudo: a Docker container that is given only the target disk does the writing, so the user must be
# in the docker group.
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

die() { echo -e "${RED}Error: $*${NC}" >&2; exit 1; }

ASSUME_YES=0
if [ "${1:-}" = "--yes" ]; then
    ASSUME_YES=1
    shift
    [ $# -ge 1 ] || die "--yes needs an explicit device"
fi
DEVICE="${1:-/dev/sdb}"
IMAGE="${2:-$HOME/rdk-generic-broadband-image.wic}"
CONTAINER_IMAGE="${RDKB_FLASH_IMAGE:-mohamedlaminek/yocto-rdk:ubuntu-20.04}"

echo -e "${YELLOW}RDK Broadband Image Flashing Tool${NC}"
echo "========================================="

[ -f "$IMAGE" ] || die "image file '$IMAGE' not found"
if [ ! -b "$DEVICE" ]; then
    lsblk -d
    die "$DEVICE is not a block device (is the SD card plugged in?)"
fi
DEVICE="$(readlink -f "$DEVICE")"
[ "$(lsblk -dno TYPE "$DEVICE")" = "disk" ] || die "$DEVICE is not a whole disk"

# Refuse anything that is not clearly a removable card
if lsblk -nro MOUNTPOINTS "$DEVICE" | grep -qE '^(/|/boot.*|/home|/usr|/var|\[SWAP\])$'; then
    die "$DEVICE holds the running system"
fi
RM="$(lsblk -dnro RM "$DEVICE")"
TRAN="$(lsblk -dnro TRAN "$DEVICE")"
if [ "$RM" != "1" ] && [ "$TRAN" != "usb" ] && [[ "$DEVICE" != /dev/mmcblk* ]]; then
    die "$DEVICE is neither removable nor USB"
fi

IMAGE_SIZE="$(stat -c %s "$IMAGE")"
DEVICE_SIZE="$(lsblk -bdno SIZE "$DEVICE" | tr -d ' ')"
[ "$DEVICE_SIZE" -ge "$IMAGE_SIZE" ] || die "$DEVICE ($DEVICE_SIZE bytes) is smaller than the image, or has no card"

docker image inspect "$CONTAINER_IMAGE" >/dev/null 2>&1 || die "Docker image $CONTAINER_IMAGE is not available"

echo "Image:  $IMAGE ($(date -r "$IMAGE" '+%F %T'))"
echo -e "${YELLOW}Target:${NC}"
lsblk -o NAME,SIZE,TYPE,TRAN,MODEL,MOUNTPOINTS "$DEVICE"
echo ""
echo -e "${YELLOW}This will ERASE all data on $DEVICE${NC}"
if [ "$ASSUME_YES" -eq 0 ]; then
    read -rp "Are you sure you want to continue? (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Aborted."
        exit 1
    fi
fi

# Desktops mount cards automatically: writing under a mounted filesystem corrupts it
lsblk -nrpo NAME,MOUNTPOINTS "$DEVICE" | awk 'NF > 1 { print $1 }' | while read -r part; do
    udisksctl unmount -b "$part" || die "cannot unmount $part, unmount it and try again"
done

echo -e "${GREEN}Starting flash process...${NC}"
# The container sees one disk and the read-only image, and nothing else of the host.
# The read-back uses direct I/O so that it checks the card itself, not the page cache.
docker run --rm --user 0 --network none --cap-drop ALL --security-opt no-new-privileges --read-only \
    --device "$DEVICE:/dev/target" \
    --mount "type=bind,source=$(readlink -f "$IMAGE"),target=/image.wic,readonly" \
    --entrypoint /bin/bash "$CONTAINER_IMAGE" -c '
        set -euo pipefail
        size=$(stat -c %s /image.wic)
        dd if=/image.wic of=/dev/target bs=4M conv=fsync
        echo "Verifying..."
        cmp -n "$size" /image.wic <(dd if=/dev/target bs=4M count=$(((size + 4194303) / 4194304)) iflag=direct status=none)
    ' || die "writing or verifying failed, do not use this card"
echo -e "${GREEN}Verified${NC}"

echo -e "${GREEN}Flash complete!${NC}"
echo "The card is not mounted, you can remove it."
