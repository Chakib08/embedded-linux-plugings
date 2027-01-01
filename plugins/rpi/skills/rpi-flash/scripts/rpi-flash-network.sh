#!/bin/bash
# Rewrite the whole SD card of a running Raspberry Pi 4 over SSH, without removing the card.
# The image is copied to the board, which then restarts once into a small system in memory that writes the card.
# Usage: rpi-flash-network.sh [-w workspace] [-t ssh-alias] --dry-run|--yes [image.wic]
#   --dry-run  do everything except writing the card, then return to the current system
#   --yes      erase the card
#   -t         alias of the board's current system, if it differs from TARGET in yocto-project.conf
set -euo pipefail
HERE="$(dirname "$(readlink -f "$0")")"
LIB="$HERE/../../../../yocto/lib/project.sh"
# Installed plugins are in <marketplace>/<plugin>/<version>/, a clone has them side by side
[ -f "$LIB" ] || LIB="$(compgen -G "$HERE/../../../../../yocto/*/lib/project.sh" | sort -V | tail -n 1)"
[ -f "$LIB" ] || { echo "Error: the yocto plugin is not installed" >&2; exit 1; }
# shellcheck source=/dev/null
. "$LIB"

usage() { sed -n '4,7s/^# \?//p' "$0" >&2; exit 2; }
die() { echo "Error: $*" >&2; exit 1; }

DIR="" ALIAS="" MODE=""
while [ $# -gt 0 ]; do
    case "$1" in
        -w) [ $# -ge 2 ] || usage; DIR="$2"; shift 2 ;;
        -t) [ $# -ge 2 ] || usage; ALIAS="$2"; shift 2 ;;
        --dry-run) MODE=dry; shift ;;
        --yes) MODE=write; shift ;;
        -*) usage ;;
        *) break ;;
    esac
done
[ -n "$MODE" ] && [ $# -le 1 ] || usage
load_project "$DIR"
TARGET="${ALIAS:-$TARGET}"
IMG="${1:-$HOME/$IMAGE.wic}"
[ -s "$IMG" ] || die "no image at $IMG, run yocto-image.sh first"
command -v cpio >/dev/null && command -v xz >/dev/null || die "cpio and xz are needed on this computer"

SSH=(ssh -o BatchMode=yes -o ConnectTimeout=8 "$TARGET")
board() { "${SSH[@]}" "PATH=\$PATH:/usr/sbin:/sbin; $1"; }

# --- What the board runs
FACTS="$(board '
    rm -rf /.card-installer   # left by an interrupted run
    tr -d "\0" < /proc/device-tree/model; echo
    sed -n "s/^DEVNAME=//p" "/sys/dev/block/$(awk "\$5 == \"/\" { print \$3; exit }" /proc/self/mountinfo)/uevent"
    awk "\$5 == \"/\" { for (i = 6; i < NF; i++) if (\$i == \"-\") print \$(i + 1) }" /proc/self/mountinfo | head -n 1
    cat /sys/block/mmcblk0/device/cid /sys/block/mmcblk0/size
    cat /proc/sys/kernel/random/boot_id
    awk "/^MemTotal/ { print \$2 }" /proc/meminfo
    df -Pk / | awk "END { print \$4 }"
    df -Pk /boot | awk "END { print \$4 }"
    sed -n "s/^os_prefix=//p" /boot/config.txt | tail -n 1
')" || die "cannot read the board's state over SSH"
{ read -r MODEL; read -r STAGE; read -r FSTYPE; read -r CID; read -r SECTORS; read -r BOOT_ID; read -r MEM_KB
  read -r ROOT_KB; read -r BOOT_KB; read -r PREFIX || true; } <<< "$FACTS"
[[ "$MODEL" == "Raspberry Pi 4"* ]] || die "the board is '$MODEL', not a Raspberry Pi 4"
[[ "$STAGE" == mmcblk0p[0-9] && "$FSTYPE" == ext4 ]] || die "the board does not run from an ext4 partition of its SD card"
SIZE="$(stat -c %s "$IMG")"
[ "$SIZE" -le $((SECTORS * 512)) ] || die "the image is larger than the card"
[ $((SIZE % 512)) -eq 0 ] || die "the image is not a whole number of sectors"

echo "Board: $MODEL, running from $STAGE"
echo "Card:  $((SECTORS / 2048)) MiB, ID $CID"
echo "Image: $IMG ($((SIZE >> 20)) MiB, $(date -r "$IMG" '+%F %T'))"

# --- The installer: this board's own busybox, with our /init
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "Compressing the image"
xz -T0 -6 --check=crc32 -c "$IMG" > "$TMP/image.xz"
XZ_KB=$(($(stat -c %s "$TMP/image.xz") / 1024 + 1))
[ $((XZ_KB + 10240)) -lt "$ROOT_KB" ] || die "the board has ${ROOT_KB}K free, the image needs ${XZ_KB}K"
[ $((XZ_KB + SIZE / 1024)) -lt $((MEM_KB * 7 / 10)) ] || die "the image does not fit in the board's memory"

mkdir -p "$TMP/root"/{bin,proc,sys,dev,mnt,work}
# Each tool comes from a busybox of the board (there can be two, one of them setuid), else from the board's own program
TOOLS="$(board '
    BOXES=$(ls /bin/busybox* /usr/bin/busybox* 2>/dev/null | while read -r b; do readlink -f "$b"; done | sort -u)
    for a in sh mount umount cp cat cut grep sleep sync dd xzcat sha256sum reboot watchdog blockdev; do
        from=""
        for b in $BOXES; do
            if "$b" --list 2>/dev/null | grep -qx "$a"; then from=$b; break; fi
        done
        [ -n "$from" ] || from=$(readlink -f "$(command -v "$a")")
        echo "$a $from"
    done')" || die "cannot list the board's tools"
while read -r a from; do
    case "$a" in watchdog|reboot|blockdev)
        # Optional, and only from busybox: systemd's reboot needs systemd. /init does without them
        if [[ "$from" != */busybox* ]]; then
            [ "$a" != watchdog ] ||
                echo "Note: the board has no watchdog tool. If the installer hangs before writing, unplug the power to go back"
            continue
        fi ;;
    esac
    [ -n "$from" ] || die "the board has no $a"
    ln -s "${from##*/}" "$TMP/root/bin/$a"
done <<< "$TOOLS"
FILES="$(awk '$1 !~ /^(watchdog|reboot|blockdev)$/ || $2 ~ /\/busybox/ { print $2 }' <<< "$TOOLS" | sort -u | xargs)"
board "tar -chf - $FILES \$(for f in $FILES; do LD_TRACE_LOADED_OBJECTS=1 \$f | grep -o '/[^ ]*'; done | sort -u) 2>/dev/null" |
    tar -xf - -C "$TMP/root"
for f in $FILES; do
    [ -f "$TMP/root$f" ] || die "could not copy $f from the board"
    [ "${f%/*}" = /bin ] || mv "$TMP/root$f" "$TMP/root/bin/"
done
install -m 0755 "$HERE/card-installer-init" "$TMP/root/init"
cat > "$TMP/root/flash.conf" <<X
MODE=$MODE
STAGE=$STAGE
CID=$CID
SECTORS=$SECTORS
SIZE=$SIZE
SHA=$(sha256sum < "$IMG" | cut -d' ' -f1)
XZ_SHA=$(sha256sum < "$TMP/image.xz" | cut -d' ' -f1)
X
(cd "$TMP/root" && find . | cpio -o -H newc -R 0:0 --quiet | gzip -9) > "$TMP/installer.gz"
[ $(($(stat -c %s "$TMP/installer.gz") / 1024 + 64)) -lt "$BOOT_KB" ] || die "/boot has only ${BOOT_KB}K free"

# --- Copy it to the board. Only a one-time tryboot start uses these files
[ -z "${KEEP_INSTALLER:-}" ] || cp "$TMP/installer.gz" "$KEEP_INSTALLER"
echo "Copying the installer and $((XZ_KB / 1024)) MiB of image to the board"
INSTALLER_SHA="$(sha256sum < "$TMP/installer.gz" | cut -d' ' -f1)"
cleanup_board() {
    board "rm -rf /.card-installer '/boot/${PREFIX}installer.gz' '/boot/${PREFIX}installer.txt'
        if [ -f /boot/tryboot.sav ]; then mv -f /boot/tryboot.sav /boot/tryboot.txt; else rm -f /boot/tryboot.txt; fi; sync"
}
board 'rm -rf /.card-installer && mkdir -m 0700 /.card-installer && cat > /.card-installer/image.xz' < "$TMP/image.xz"
board "cat > '/boot/${PREFIX}installer.gz'" < "$TMP/installer.gz"
board "set -e
    if [ -f /boot/tryboot.txt ] && [ ! -f /boot/tryboot.sav ]; then mv /boot/tryboot.txt /boot/tryboot.sav; fi
    sed -e 's/ *\(root\|rootfstype\|init\)=[^ ]*//g; s/ *rootwait//; s/\$/ panic=10/' '/boot/${PREFIX}cmdline.txt' > '/boot/${PREFIX}installer.txt'
    { cat /boot/config.txt; printf '\n[all]\ncmdline=installer.txt\ninitramfs installer.gz followkernel\n'; } > /boot/tryboot.txt
    sync; echo 3 > /proc/sys/vm/drop_caches
    [ \"\$(sha256sum < '/boot/${PREFIX}installer.gz' | cut -d' ' -f1)\" = $INSTALLER_SHA ]" ||
    { cleanup_board; die "could not install the installer in /boot"; }

echo "Restarting the board into the installer"
board 'systemctl reboot --reboot-argument="0 tryboot"' || true

# --- The old system answers again after a dry run or a failure; a new host key means the new system is up
DEADLINE=$((SECONDS + 900))
while [ $SECONDS -lt $DEADLINE ]; do
    sleep 5
    if OUT="$(board 'cat /proc/sys/kernel/random/boot_id' 2>&1)"; then
        [ "$OUT" != "$BOOT_ID" ] || continue
        LOG="$(board 'cat /.card-installer/log' 2>/dev/null)" || LOG="The installer left no log: it did not start"
        cleanup_board
        echo "The previous system is running again. Installer log:"
        sed 's/^/    /' <<< "$LOG"
        [ "$MODE" = dry ] && grep -q '^DRY RUN OK$' <<< "$LOG" && exit 0
        exit 1
    elif grep -qiE 'host key verification failed|identification has changed' <<< "$OUT" && [ "$MODE" = write ]; then
        echo "The board answers with a new host key: the new system is running. Confirm it with wait-board.sh --reflashed"
        exit 0
    fi
done
die "the board did not answer for 15 minutes. If the card was written, the new system may have another IP address"
