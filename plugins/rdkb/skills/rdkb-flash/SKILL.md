---
name: rdkb-flash
description: Prepare the built RDK-B image and put it on the Raspberry Pi 4, either over SSH with automatic fallback (no SD card handling) or by flashing the SD card in this computer. Use after a successful image build, when the board needs the new image.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/rdk-image.sh" *), Bash(bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-remote-flash.sh" --check)
---

# Put an image on the board

Board running RDK-B: update it over SSH. Anything else: flash the SD card plugged into this computer.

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

## 2. Choose the method

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-remote-flash.sh" --check
```

This changes nothing on the board. Follow the `method` it prints, and tell the user the `reason`:

| `method` | Meaning | Do |
|---|---|---|
| `ssh` | RDK-B with update slots | Section 3 |
| `ssh-setup` | RDK-B without update slots | Section 3 with `--setup`, after asking the user |
| `sdcard` | Not RDK-B, not a Raspberry Pi 4, unknown layout, or no answer over SSH | Section 4 |

If the reason is that the board does not answer, first ask the user whether it is powered on and connected, and check again:
an RDK-B board that is off or still booting does not need its card removed. If the user asks for the SD card, use section 4.

## 3. Update over SSH

Tell the user that the board will reboot, and get their go-ahead. Then run in the background (about 4 minutes):

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-remote-flash.sh"
```

It writes the image to the unused slot, verifies it, starts it once, checks that the right image runs with no new failed
units, and only then makes it permanent. Exit code 0 with `is now the default` means success. If the new image crashes, hangs
or is not healthy, the board goes back to the previous one.

- `--setup`: needed once per SD card, adds two 2 GB partitions to the card in use. Ask the user first, and save
  the partition table, `/boot` and `/nvram` to this computer before running it.
- `--clean`: start with the image's own `/nvram`. By default the board keeps its settings and SSH host key.
- `--no-commit`: leave the image on trial. Any reset, or 15 minutes, returns to the previous image. Keep it with
  `ssh rpi-rdkb /usr/sbin/rdkb-ab commit`.

| Partition | Use |
|---|---|
| `p1` | Boot files: recovery kernel at the top level, slot kernels in `a/` and `b/` |
| `p2` | Recovery system, never written over SSH |
| `p3`, `p4` | Slots A and B |

`/usr/sbin/rdkb-ab status` on the board shows the running and the default slot. `/usr/sbin/rdkb-ab recovery` makes `p2` the default again.
The board side is the `rdkb-ab-update` recipe in `meta-custom-rdkb`. The kernel, device trees, `config.txt` and root
filesystem come from the new image; the Raspberry Pi firmware files (`start4.elf`) do not: use the SD card for those. If the board does not come back within 15 minutes, ask the
user to power-cycle it.

The host key does not change, so do not use `--reflashed` afterwards. Continue with the `rdkb-board-test` skill.

## 4. Flash the SD card in this computer

This erases a disk. The user plugs in the card and approves the disk; you run the script. It also removes the update slots:
the next update over SSH needs `--setup` again.

### Find the card

1. Record the disks before the card is plugged in: `lsblk -d -o NAME,SIZE,RM,TRAN,MODEL`
2. Ask the user to power off the board (`poweroff` over SSH first, if they agree), move its SD card to this computer,
   and tell you when it is plugged in. Tell them that `/nvram` (Wi-Fi, syscfg) is on the card and is erased too.
3. Run `lsblk` again. The card is the disk that appeared or whose size changed from 0B. If that is not clearly one
   disk, stop and ask.

### Flash

1. Get approval for this flash: name the device, its size and model, and the image build time, and ask whether to
   erase it. Plugging in the card is not approval, and neither is an earlier flash.
2. Run `lsblk` once more to check the disk is still the same, then flash the approved device:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/flash-rdk.sh" --yes /dev/sdX
   ```
   Success is exit code 0 with `Verified` and `Flash complete!`. On any error, do not let the user boot the card.
3. Ask the user to put the card back and power the board. Then wait for it, and refresh its host key, with the
   `rdkb-board-test` skill.

`flash-rdk.sh` writes through a Docker container that gets only the target disk and the read-only image, so it needs no
sudo, but `docker ps` must work. It refuses the system disk, disks that are neither removable nor USB, and cards smaller
than the image. It unmounts the card's partitions, writes, and reads the data back to verify it. Never bypass its checks
or give a container another disk. Without `--yes` it asks for a typed `yes`, for users who run it by hand.
