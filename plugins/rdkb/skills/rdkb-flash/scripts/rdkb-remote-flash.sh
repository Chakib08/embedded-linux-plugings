#!/bin/bash
# Update the RDK-B image on the board over SSH, without removing the SD card.
# Usage: rdkb-remote-flash.sh --check [target]
#        rdkb-remote-flash.sh [--setup] [--clean] [--no-commit] [target] [image]
#   --check      only print how to flash this board: method=ssh, ssh-setup or sdcard. Changes nothing
#   --setup      add the two slot partitions first (once per SD card)
#   --clean      start with the image's own /nvram instead of keeping the board's settings
#   --no-commit  leave the new image on trial: it goes back by itself after 15 minutes or at the next reset
set -euo pipefail

CHECK=0 SETUP=0 CLEAN="" COMMIT=1
while [[ "${1:-}" == --* ]]; do
    case "$1" in
        --check) CHECK=1 ;;
        --setup) SETUP=1 ;;
        --clean) CLEAN="--clean" ;;
        --no-commit) COMMIT=0 ;;
        *) echo "Unknown option $1" >&2; exit 2 ;;
    esac
    shift
done
TARGET="${1:-rpi-rdkb}"
IMAGE="${2:-$HOME/rdk-generic-broadband-image.wic}"
AB="${RDKB_AB_SCRIPT:-${RDKB_WORKSPACE:-$HOME/rdkb-dev}/meta-custom-rdkb/recipes-core/rdkb-ab-update/files/rdkb-ab}"
BOOT_TIMEOUT=240

die() { echo "Error: $*" >&2; exit 1; }
board() { ssh -o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=5 "$TARGET" "$@"; }
ab() { board "sh /tmp/rdkb-ab $*"; }
value() { sed -n "s/^$1=//p" <<<"$2"; }

push_script() { board 'cat > /tmp/rdkb-ab' < "$AB"; }

# Read-only query; RDK-B restarts its SSH server while booting, so allow for short dropouts.
# Exit code 255 is a connection failure; anything else comes from the command itself.
query() {
    local out rc
    for _ in 1 2 3 4 5 6; do
        rc=0
        out="$(board "$@")" || rc=$?
        [ "$rc" -eq 255 ] || { echo "$out"; return "$rc"; }
        sleep 5
    done
    return 255
}

# Wait for a boot other than the one with the given ID
wait_boot() {
    local old="$1" end=$((SECONDS + BOOT_TIMEOUT)) id
    while [ "$SECONDS" -lt "$end" ]; do
        id="$(board 'cat /proc/sys/kernel/random/boot_id' 2>/dev/null || true)"
        [ -z "$id" ] || [ "$id" = "$old" ] || return 0
        sleep 3
    done
    return 1
}

# Set METHOD and REASON. The SSH update only fits RDK-B on a Raspberry Pi 4 that runs from the SD card layout it knows.
choose_method() {
    local facts image model root slots
    METHOD=sdcard
    if ! facts="$(query '
        echo "image=$(sed -n "s/^imagename://p" /version.txt 2>/dev/null)"
        echo "model=$(tr -d "\000" < /proc/device-tree/model 2>/dev/null)"
        echo "root=$(sed -n "s/.*root=\([^ ]*\).*/\1/p" /proc/cmdline)"
        if [ -b /dev/mmcblk0p3 ] && [ -b /dev/mmcblk0p4 ]; then echo slots=yes; else echo slots=no; fi')"; then
        REASON="$TARGET does not answer over SSH"
        return
    fi
    image="$(value image "$facts")" model="$(value model "$facts")"
    root="$(value root "$facts")" slots="$(value slots "$facts")"
    if [[ "$image" != rdkb-* ]]; then
        REASON="$TARGET does not run RDK-B"
    elif [[ "$model" != "Raspberry Pi 4"* ]]; then
        REASON="$TARGET is not a Raspberry Pi 4 (${model:-unknown model})"
    elif [[ "$root" != /dev/mmcblk0p[234] ]]; then
        REASON="$TARGET has an unknown disk layout (root=${root:-unknown})"
    elif [ "$slots" = yes ]; then
        METHOD=ssh REASON="$TARGET runs $image and has update slots"
    else
        METHOD=ssh-setup REASON="$TARGET runs $image but has no update slots yet"
    fi
}

choose_method
if [ "$CHECK" -eq 1 ]; then
    echo "method=$METHOD"
    echo "reason=$REASON"
    exit 0
fi
[ "$METHOD" != sdcard ] || die "$REASON, flash its SD card instead"

[ -f "$IMAGE" ] || die "image $IMAGE not found"
[ -f "$AB" ] || die "$AB not found"
push_script || die "cannot reach $TARGET over SSH"

STATUS="$(ab status)"
echo "$STATUS"
if [ "$(value slots "$STATUS")" = no ]; then
    [ "$SETUP" -eq 1 ] || die "this SD card has no update slots yet, run again with --setup to add them"
    RESULT="$(ab init)"
    echo "$RESULT"
    if grep -q 'reboot needed' <<<"$RESULT"; then
        BOOT_ID="$(board 'cat /proc/sys/kernel/random/boot_id')"
        board 'systemctl reboot' || true
        wait_boot "$BOOT_ID" || die "the board did not come back after adding the partitions"
        push_script
    fi
fi

read -r SLOT DEVICE CAPACITY <<<"$(ab target)"
[ -n "${CAPACITY:-}" ] || die "no slot is available"

# The image has two partitions: boot (FAT), then the root filesystem
mapfile -t PARTS < <(/usr/sbin/sfdisk -d "$IMAGE" | sed -nE 's/.*start= *([0-9]+), size= *([0-9]+).*/\1 \2/p')
[ "${#PARTS[@]}" -eq 2 ] || die "$IMAGE does not have the expected two partitions"
extract() {   # extract <partition index>
    local start size
    read -r start size <<<"${PARTS[$1]}"
    dd if="$IMAGE" iflag=skip_bytes,count_bytes skip=$((start * 512)) count=$((size * 512)) bs=4M status=none
}
ROOT_SIZE=$((${PARTS[1]#* } * 512))
[ "$ROOT_SIZE" -le "$CAPACITY" ] || die "the root filesystem does not fit in slot $SLOT"

echo "Writing slot $SLOT ($DEVICE) on $TARGET"
ROOT_SUM="$(extract 1 | sha256sum | cut -d' ' -f1)"
BOOT_SUM="$(extract 0 | sha256sum | cut -d' ' -f1)"
extract 1 | gzip -1 | ab write-rootfs "$ROOT_SIZE" "$ROOT_SUM"
NEW_IMAGE="$(value image "$(extract 0 | gzip -1 | ab write-boot "$BOOT_SUM" $CLEAN)")"
[ -n "$NEW_IMAGE" ] || die "the slot was not prepared"

FAILED_BEFORE="$(query 'systemctl --failed --no-legend --plain' | awk '{ print $1 }' | sort)"
BOOT_ID="$(board 'cat /proc/sys/kernel/random/boot_id')"
echo "Starting $NEW_IMAGE on trial"
ab try || true   # the connection may drop before the command returns

wait_boot "$BOOT_ID" || die "the board does not answer. It goes back to the previous image at the next reset: wait 15 minutes, or power-cycle it."
STATUS="$(query '/usr/sbin/rdkb-ab status')" || die "cannot read the board's status"
echo "$STATUS"
[ "$(value booted "$STATUS")" = "$SLOT" ] || die "slot $SLOT did not start, the board is back on $(value booted "$STATUS")"

PROBLEM=""
[ "$(value image "$STATUS")" = "$NEW_IMAGE" ] || PROBLEM="wrong image is running"
END=$((SECONDS + 180))
while STATE="$(query 'systemctl is-system-running' || true)"; [ "$STATE" != running ] && [ "$STATE" != degraded ]; do
    [ "$SECONDS" -lt "$END" ] || { PROBLEM="startup did not finish (state: $STATE)"; break; }
    sleep 5
done
FAILED_NOW="$(query 'systemctl --failed --no-legend --plain' | awk '{ print $1 }' | sort)"
NEW_FAILED="$(comm -13 <(echo "$FAILED_BEFORE") <(echo "$FAILED_NOW") | xargs)"
[ -z "$NEW_FAILED" ] || PROBLEM="${PROBLEM:+$PROBLEM; }new failed units: $NEW_FAILED"

if [ -n "$PROBLEM" ]; then
    echo "The new image is not healthy: $PROBLEM" >&2
    if [ "$COMMIT" -eq 1 ]; then
        BOOT_ID="$(board 'cat /proc/sys/kernel/random/boot_id')"
        board 'systemctl reboot' || true
        wait_boot "$BOOT_ID" && echo "The board is back on the previous image" >&2
    fi
    exit 1
fi

echo "Healthy: $NEW_IMAGE, system $STATE"
if [ "$COMMIT" -eq 1 ]; then
    query '/usr/sbin/rdkb-ab commit' || die "the commit failed, the board will go back to the previous image"
else
    echo "On trial. Keep it with: ssh $TARGET /usr/sbin/rdkb-ab commit"
fi
