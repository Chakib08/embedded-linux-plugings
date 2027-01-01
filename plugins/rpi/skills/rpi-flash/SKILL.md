---
name: rpi-flash
description: Raspberry Pi 4 additions to yocto-flash - writes the whole SD card over the network while the card stays in the running board, or sends you to flashing the card in this computer. Use after a successful Raspberry Pi image build, when the board needs the new image.
---

# Put an image on the Raspberry Pi 4

Extends `yocto:yocto-flash`.

## 1. Prepare the image

Follow section 1 of `yocto:yocto-flash` with `-w ~/rpi-dev`.

## 2. Choose the method

| The board | Method |
|---|---|
| Is a Raspberry Pi 4 that answers over SSH and runs from its SD card | Over the network, section 3 |
| Does not start, or anything else | The card in this computer: sections 3 and 4 of `yocto:yocto-flash` |

Both erase the whole card, and neither can go back to the old system.

## 3. Flash over the network

`rpi-flash-network.sh` copies the image to the board, which restarts once into a small system in memory, loads the image
into memory, writes the card, reads it back and restarts. It needs the firmware's `tryboot`, systemd and busybox on
the board, a mounted `/boot`, and free space on the root filesystem for the compressed image.

1. Dry run. It does everything except writing the card: the image is written to memory and read back with the same code and
   the board's own tools, and the board comes back to its current system. It restarts the
   board twice, so ask first:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/rpi-flash-network.sh" -w <workspace> --dry-run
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
4. Continue with the `yocto:yocto-board-test` skill and `--reflashed`. `card-installer.log` in the new boot partition must
   contain `Verified`.
