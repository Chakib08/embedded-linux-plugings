---
name: yocto-flash
description: Prepare a built Yocto image and write it to the board's whole SD card, with the card in this computer. Use after a successful image build, when the board needs the new image. The rpi, jetson and rdkb plugins add flashing over the network.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/yocto-image.sh" *)
---

# Put an image on the board

If the project's `yocto-project.conf` lists a flash skill in `EXTENSION_SKILLS`, load it first: it may have a
method that keeps the current system as a fallback.

## 1. Prepare the image

Name the packages the image must contain, so that a stale or incomplete image is caught before flashing:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/yocto-image.sh" -w <workspace> <packages>
```

The script checks the image manifest for those packages, then replaces `~/$IMAGE-$MACHINE.wic.bz2` and `~/$IMAGE.wic`.
The old files are kept if anything fails.

Check that the build time it prints is the build you just made: a no-op bitbake leaves the old image in place.
Keep the printed `imagename`: the tester compares it with the running image on the board.

## 2. Choose the method

A flash skill in `EXTENSION_SKILLS` may be able to flash the board over the network, with the card left in place. Without one,
or if the board does not start, use sections 3 and 4, with the card in this computer.

These erase the whole card: the current system, its settings and any other partition. They cannot go back to the old system. A
project that needs a fallback uses two system partitions (A/B), as the `rdkb` plugin does.

## 3. Find the card in this computer

1. Record the disks before the card is plugged in: `lsblk -d -o NAME,SIZE,RM,TRAN,MODEL`
2. Ask the user to power off the board (`poweroff` over SSH first, if they agree), move its SD card to this computer,
   and tell you when it is plugged in. Tell them that everything on the card is erased,
   including the current system and its settings.
3. Run `lsblk` again. The card is the disk that appeared or whose size changed from 0B. If that is not clearly one
   disk, stop and ask.

## 4. Flash the card in this computer

This erases a disk. The user approves the disk; you run the script.

1. Get approval for this flash: name the device, its size and model, and the image build time, and ask whether to
   erase it. Plugging in the card is not approval, and neither is an earlier flash.
2. Run `lsblk` once more to check the disk is still the same, then flash the approved device:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/flash-sd.sh" -w <workspace> --yes /dev/sdX
   ```
   Success is exit code 0 with `Verified` and `Flash complete!`. On any error, do not let the user boot the card.
3. Ask the user to put the card back and power the board. Then wait for it, and refresh its host key, with the
   `yocto-board-test` skill.

`flash-sd.sh` writes through a Docker container that gets only the target disk and the read-only image, so it needs no
sudo, but `docker ps` must work. It refuses the system disk, disks that are neither removable nor USB, and cards smaller
than the image. It unmounts the card's partitions, writes, and reads the data back to verify it. Never bypass its checks
or give a container another disk. Without `--yes` it asks for a typed `yes`, for users who run it by hand.
