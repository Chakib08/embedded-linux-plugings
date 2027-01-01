---
name: yocto-flash
description: Prepare a built Yocto image and write it to the board's whole SD card, over the network while the card stays in a running Raspberry Pi 4, or with the card in this computer. Use after a successful image build, when the board needs the new image.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/yocto-image.sh" *)
---

# Put an image on the board

If the project's `yocto-project.conf` lists a flash skill in `EXTENSION_SKILLS`, load it first: it may have a
method that keeps the current system as a fallback.

## 1. Prepare the image

Name the packages the image must contain, so that a stale or incomplete image is caught before flashing:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/yocto-image.sh" -w <workspace> hello-claude
```

The script checks the image manifest for those packages, then replaces `~/$IMAGE-$MACHINE.wic.bz2` and `~/$IMAGE.wic`.
The old files are kept if anything fails.

Check that the build time it prints is the build you just made: a no-op bitbake leaves the old image in place.
Keep the printed `imagename`: the tester compares it with the running image on the board.

## 2. Choose the method

- The board is a Raspberry Pi 4 that answers over SSH and runs from its SD card: section 3, the card stays in the board.
- Anything else, or a board that no longer starts: sections 4 and 5, with the card in this computer.

Both erase the whole card: the current system, its settings and any other partition. Neither can go back to the old
system. A project that needs a fallback uses two system partitions (A/B), as the RDK-B extension does.

## 3. Flash over the network

`flash-over-network.sh` copies the image to the board, which restarts once into a small system in memory, loads the image
into memory, writes the card, reads it back and restarts. It needs the firmware's `tryboot`, systemd and busybox on
the board, a mounted `/boot`, and free space on the root filesystem for the compressed image.

1. Dry run. It does everything except writing the card: the image is written to memory and read back with the same code and
   the board's own tools, and the board comes back to its current system. It restarts the
   board twice, so ask first:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/flash-over-network.sh" -w <workspace> --dry-run
   ```
   Go on only after exit code 0 and `DRY RUN OK`. Add `-t <ssh alias>` if the board currently runs another project's
   system, whose alias differs from this workspace's `TARGET`.
2. Get approval for this flash: name the board, its address, the card size and the image build time the dry run printed,
   and say that everything on the card is erased. Tell the user to keep the board powered: until the write starts any
   failure returns to the current system, but after that there is no way back without putting the card in a computer.
3. Run the same command with `--yes` instead of `--dry-run`. Exit code 0 means a system with a new host key answers.
   Exit code 1 with an installer log means the old system is still there: read the log, do not repeat blindly.
   If it reports that the board does not answer, ask the user to restart it: the previous system starts again if nothing
   was written, and its `/boot` still has the installer's files. Otherwise look for the board's MAC address on the network before
   asking the user to move the card.
4. Continue with the `yocto-board-test` skill and `--reflashed`. `card-installer.log` in the new boot partition must
   contain `Verified`.

## 4. Find the card in this computer

1. Record the disks before the card is plugged in: `lsblk -d -o NAME,SIZE,RM,TRAN,MODEL`
2. Ask the user to power off the board (`poweroff` over SSH first, if they agree), move its SD card to this computer,
   and tell you when it is plugged in. Tell them that everything on the card is erased,
   including the current system and its settings.
3. Run `lsblk` again. The card is the disk that appeared or whose size changed from 0B. If that is not clearly one
   disk, stop and ask.

## 5. Flash the card in this computer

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
