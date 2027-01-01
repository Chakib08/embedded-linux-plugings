#!/bin/bash
# Rewrite the whole SD card of a running Jetson Nano over SSH, without removing the card.
# The image is copied to the board's memory. The board then restarts, and writes the card at the end of its shutdown.
# Usage: jetson-flash-network.sh [-w workspace] --dry-run|--yes [image.wic]
#   --dry-run  do everything except writing the card, then return to the current system
#   --yes      erase the card
# YOCTO_IMAGE=<image> in front selects another image of the workspace.
set -euo pipefail
HERE="$(dirname "$(readlink -f "$0")")"
LIB="$HERE/../../../../yocto/lib/project.sh"
# Installed plugins are in <marketplace>/<plugin>/<version>/, a clone has them side by side
[ -f "$LIB" ] || LIB="$(compgen -G "$HERE/../../../../../yocto/*/lib/project.sh" | sort -V | tail -n 1)"
[ -f "$LIB" ] || { echo "Error: the yocto plugin is not installed next to this one" >&2; exit 1; }
# shellcheck source=/dev/null
. "$LIB"

usage() { sed -n '4,7s/^# \?//p' "$0" >&2; exit 2; }
die() { echo "Error: $*" >&2; exit 1; }

DIR="" MODE=""
while [ $# -gt 0 ]; do
    case "$1" in
        -w) [ $# -ge 2 ] || usage; DIR="$2"; shift 2 ;;
        --dry-run) MODE=dry; shift ;;
        --yes) MODE=write; shift ;;
        -*) usage ;;
        *) break ;;
    esac
done
[ -n "$MODE" ] && [ $# -le 1 ] || usage
load_project "$DIR"
IMG="${1:-$HOME/$IMAGE.wic}"
[ -s "$IMG" ] || die "no image at $IMG, run jetson-sdimage.sh first"
GZIP_TOOL="$(command -v pigz || command -v gzip)"

SSH=(ssh -o BatchMode=yes -o ConnectTimeout=8 "$TARGET")
board() { "${SSH[@]}" "PATH=\$PATH:/usr/sbin:/sbin; $1"; }

FACTS="$(board '
    tr -d "\0" < /proc/device-tree/model; echo
    awk "\$2 == \"/\" { d = \$1 \" \" \$3 } END { print d }" /proc/mounts
    cat /sys/block/mmcblk0/device/cid /sys/block/mmcblk0/size
    cat /proc/sys/kernel/random/boot_id
    awk "/^MemAvailable/ { print \$2 }" /proc/meminfo
    readlink -f /bin/busybox.nosuid
    [ -x /lib/systemd/systemd-shutdown ] && echo systemd
')" || die "cannot read the board's state over SSH"
{ read -r MODEL; read -r ROOT; read -r CID; read -r SECTORS; read -r BOOT_ID; read -r MEM_KB; read -r BUSYBOX
  read -r INIT || true; } <<< "$FACTS"
[[ "$MODEL" == *"Jetson Nano"* ]] || die "the board is '$MODEL', not a Jetson Nano"
[ "$ROOT" = "/dev/mmcblk0p1 ext4" ] || die "the board runs from '$ROOT', not from the first partition of its SD card"
[ "$INIT" = systemd ] && [ -n "$BUSYBOX" ] || die "the board's system has no systemd or busybox"
SIZE="$(stat -c %s "$IMG")"
[ "$SIZE" -le $((SECTORS * 512)) ] || die "the image is larger than the card"
[ $((SIZE % 512)) -eq 0 ] || die "the image is not a whole number of sectors"
echo "Board: $MODEL"
echo "Card:  $((SECTORS / 2048)) MiB, ID $CID"
echo "Image: $IMG ($((SIZE >> 20)) MiB, $(date -r "$IMG" '+%F %T'))"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "Compressing the image"
SAMPLE_SIZE=$((64 * 1048576 + 1536))
sha256sum < "$IMG" > "$TMP/sha" &
"$GZIP_TOOL" -c "$IMG" > "$TMP/image.gz"
wait $!
head -c "$SAMPLE_SIZE" "$IMG" > "$TMP/sample"
"$GZIP_TOOL" -c "$TMP/sample" > "$TMP/sample.gz"
GZ_KB=$(($(stat -c %s "$TMP/image.gz") / 1024 + 1))
# The image, the 64 MiB rehearsal and its compressed copy, and as much again for the programs that write
[ $((GZ_KB + 400000)) -lt "$MEM_KB" ] || die "the image needs ${GZ_KB}K of memory, the board has ${MEM_KB}K"
cat > "$TMP/flash.conf" <<X
MODE=$MODE
CID=$CID
SECTORS=$SECTORS
SIZE=$SIZE
SHA=$(cut -d' ' -f1 "$TMP/sha")
GZ_SHA=$(sha256sum < "$TMP/image.gz" | cut -d' ' -f1)
SAMPLE_SIZE=$SAMPLE_SIZE
SAMPLE_SHA=$(sha256sum < "$TMP/sample" | cut -d' ' -f1)
X

# --- All in the board's memory: a power cut or "umount /run/initramfs" undoes it
RAM=/run/initramfs
cleanup_board() { board "umount $RAM 2>/dev/null; rm -f /.card-writer.log" || true; }
echo "Copying $((GZ_KB / 1024)) MiB to the board's memory"
board "set -e
    rm -f /.card-writer.log
    ! grep -q ' $RAM ' /proc/mounts || umount $RAM
    mkdir -p $RAM
    mount -t tmpfs -o mode=0700,size=$((GZ_KB + 200000))k tmpfs $RAM
    cd $RAM
    mkdir bin lib dev proc sys run mnt oldroot
    cp $BUSYBOX bin/busybox
    for a in sh cat cut cp dd grep mount printf reboot rm sha256sum sleep sort sync umount zcat; do
        ./bin/busybox --list | grep -qx \$a
        ln -s busybox bin/\$a
    done
    for l in \$(LD_TRACE_LOADED_OBJECTS=1 $BUSYBOX | grep -o '/[^ ]*'); do
        mkdir -p .\${l%/*}
        cp -L \$l .\$l
    done" || { cleanup_board; die "could not prepare the board's memory"; }
tar -C "$TMP" -cf - image.gz sample.gz flash.conf | board "tar -C $RAM -xf -" ||
    { cleanup_board; die "could not copy the image"; }
# The program goes last: systemd only hands over when it is there
board "set -e
    . $RAM/flash.conf
    [ \"\$(sha256sum < $RAM/image.gz | cut -d' ' -f1)\" = \$GZ_SHA ]
    cat > $RAM/shutdown.new
    chmod 0755 $RAM/shutdown.new
    chroot $RAM /bin/sh -n /shutdown.new
    mv $RAM/shutdown.new $RAM/shutdown" < "$HERE/card-writer" ||
    { cleanup_board; die "the copy on the board is not right"; }

echo "Restarting the board ($MODE)"
board 'systemctl reboot' || true

# --- The old system answers again after a dry run or a failure; a new host key means the new system is up
DEADLINE=$((SECONDS + 1500))
while [ $SECONDS -lt $DEADLINE ]; do
    sleep 5
    if OUT="$(board 'cat /proc/sys/kernel/random/boot_id' 2>&1)"; then
        [ "$OUT" != "$BOOT_ID" ] || continue
        LOG="$(board 'cat /.card-writer.log' 2>/dev/null)" || LOG="The card writer left no log: it did not start"
        cleanup_board
        echo "The previous system is running again. Log:"
        sed 's/^/    /' <<< "$LOG"
        [ "$MODE" = dry ] && grep -q '^DRY RUN OK$' <<< "$LOG" && exit 0
        exit 1
    elif grep -qiE 'host key verification failed|identification has changed' <<< "$OUT" && [ "$MODE" = write ]; then
        echo "The board answers with a new host key: the new system is running. Confirm it with wait-board.sh --reflashed"
        exit 0
    fi
done
die "the board did not answer for 25 minutes. If the card was written, the new system may have another IP address"
