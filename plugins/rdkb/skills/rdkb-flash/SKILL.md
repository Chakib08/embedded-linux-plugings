---
name: rdkb-flash
description: RDK-B additions to yocto-flash - checks the board, then updates it over SSH with automatic fallback if it runs RDK-B, or sends you to flashing the SD card in this computer. Use after a successful RDK-B image build, when the board needs the new image.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-remote-flash.sh" --check)
---

# Put an RDK-B image on the board

Extends `yocto:yocto-flash`. Board running RDK-B: update it over SSH. Anything else: flash the SD card plugged into this
computer.

## 1. Prepare the image

Follow section 1 of `yocto:yocto-flash` with `-w ~/rdkb-dev`. It replaces `~/rdk-generic-broadband-image.wic`, which the
update below installs.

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

The host key does not change, so do not use `--reflashed` afterwards. Continue with `yocto:yocto-board-test` and `rdkb:rdkb-board-test`.

## 4. Flash the SD card in this computer

Follow sections 3 and 4 of `yocto:yocto-flash` with `-w ~/rdkb-dev`. This also erases `/nvram` (Wi-Fi, syscfg) and removes the
update slots: the next update over SSH needs `--setup` again.
