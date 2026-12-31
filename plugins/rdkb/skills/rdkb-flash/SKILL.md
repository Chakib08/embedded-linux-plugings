---
name: rdkb-flash
description: Prepare the built RDK-B image and flash it to the Raspberry Pi 4 SD card, without root. Copies and decompresses the image from the Yocto deploy directory, asks the user to plug in the card, gets their approval for the exact disk, then flashes and verifies it. Use after a successful image build, when the board needs the new image.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/rdk-image.sh" *)
---

# Prepare the image and flash the SD card

Flashing erases a disk. The user plugs in the card and approves the disk; you run the scripts.

## 1. Prepare the image

Name the packages the image must contain, so that a stale or incomplete image is caught before flashing:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/rdk-image.sh" hello-claude
```

The script checks the image manifest for those packages, then replaces
`~/rdk-generic-broadband-image-raspberrypi4-rdk-broadband.wic.bz2` and `~/rdk-generic-broadband-image.wic`.
The old files are kept if anything fails. Override the workspace with `RDKB_WORKSPACE`.

Check that the build time it prints is the build you just made: a no-op bitbake leaves the old image in place.
Keep the printed `imagename`: the tester compares it with `/version.txt` on the board.

## 2. Find the SD card

1. Record the disks before the card is plugged in: `lsblk -d -o NAME,SIZE,RM,TRAN,MODEL`
2. Ask the user to power off the board (`poweroff` over SSH first, if they agree), move its SD card to this computer,
   and tell you when it is plugged in. Tell them that `/nvram` (Wi-Fi, syscfg) is on the card and is erased too.
3. Run `lsblk` again. The card is the disk that appeared or whose size changed from 0B. If that is not clearly one
   disk, stop and ask.

## 3. Flash

1. Get approval for this flash: name the device, its size and model, and the image build time, and ask whether to
   erase it. Plugging in the card is not approval, and neither is an earlier flash.
2. Run `lsblk` once more to check the disk is still the same, then flash the approved device:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/flash-rdk.sh" --yes /dev/sdX
   ```
   Success is exit code 0 with `Verified` and `Flash complete!`. On any error, do not let the user boot the card.
3. Ask the user to put the card back and power the board. Then wait for it, and refresh its host key, with the
   `rdkb-board-test` skill.

The script writes through a Docker container that gets only the target disk and the read-only image, so it needs no
sudo, but `docker ps` must work. It refuses the system disk, disks that are neither removable nor USB, and cards smaller
than the image. It unmounts the card's partitions, writes, and reads the data back to verify it. Never bypass its checks
or give a container another disk. Without `--yes` it asks for a typed `yes`, for users who run it by hand.
