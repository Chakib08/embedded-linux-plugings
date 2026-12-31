---
name: flash-rdk
description: Flash the prepared RDK-B image to an SD card for the Raspberry Pi 4, without root. Asks the user to plug in the card, identifies the device, gets their approval, then flashes and verifies it. Use after rdk-image, when the board needs the new image.
---

# Flash the SD card

This erases a disk. The user plugs in the card and approves the disk; you run the script.

1. **Prepare.** `~/rdk-generic-broadband-image.wic` must come from the `rdk-image` skill, for the current build.
2. **Record the disks before the card is plugged in:**
   ```bash
   lsblk -d -o NAME,SIZE,RM,TRAN,MODEL
   ```
3. **Ask the user** to power off the board (`poweroff` over SSH first, if they agree), move its SD card to this
   computer, and tell you when it is plugged in. Tell them that `/nvram` (Wi-Fi, syscfg) is on the card and is erased too.
4. **Identify the card.** Run `lsblk` again. The card is the disk that appeared or whose size changed from 0B.
   If that is not clearly one disk, stop and ask.
5. **Check access.** The script writes through a Docker container, so it needs no sudo: `docker ps` must work.
6. **Get approval** for this flash: name the device, its size and model, and the image build time, and ask whether to
   erase it. Plugging in the card is not approval, and neither is an earlier flash.
7. **Flash.** Run `lsblk` once more to check the disk is still the same, then use the approved device. It takes a few
   minutes, so run it in the background:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/flash-rdk.sh" --yes /dev/sdX
   ```
   Success is exit code 0 with `Verified` and `Flash complete!`. On any error, do not let the user boot the card.
8. **Ask the user** to put the card back and power the board. Then wait for it, and refresh its host key, with the
   `rdkb-board-test` skill.

The script refuses the system disk, disks that are neither removable nor USB, and cards smaller than the image.
It unmounts the card's partitions, writes, and reads the data back to verify it. The container gets only the target
disk and the read-only image. Never give a container another disk, or bypass the script's checks. Without `--yes` it asks for a
typed `yes`, for users who run it by hand.
