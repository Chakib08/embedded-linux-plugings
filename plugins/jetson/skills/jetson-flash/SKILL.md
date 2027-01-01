---
name: jetson-flash
description: Jetson Nano additions to yocto-flash - makes the SD card image from the meta-tegra build, writes it over the network while the card stays in the running board or with the card in this computer, and explains the boot firmware in the board's QSPI memory. Use after a successful Jetson image build, when the board needs the new image.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/jetson-sdimage.sh" *)
---

# Put an image on the Jetson Nano

Extends `yocto:yocto-flash`. Its `flash-over-network.sh` only works on a Raspberry Pi 4; the Jetson has its own script here.

| The board | Method |
|---|---|
| Runs from its SD card and answers on `ssh jetson` | Over the network, section 3 |
| Does not start, or has never run one of these images | The card in this computer, section 4 |

## 1. Make the SD card image

Name the packages the image must contain. This replaces `yocto-image.sh`, because the build makes no `.wic`:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/jetson-sdimage.sh" -w ~/jetson-dev <packages>
```

For the Sato desktop image, put `YOCTO_IMAGE=custom-jetson-image-sato` in front of this command and of the flash scripts.

It runs meta-tegra's `dosdcard.sh` in the build container, on files only, and replaces `~/custom-jetson-image.wic`. Check that the
build time it prints is the build you just made, and keep the printed `imagename`.

## 2. Check the boot firmware

The 4GB developer kit starts from two places:

| Where | What |
|---|---|
| QSPI memory on the module | The whole boot chain: NVIDIA's boot stages, U-Boot and the device tree |
| SD card | One partition, `APP`: the root filesystem with `/boot` (kernel and `extlinux.conf`) |

Writing the card does not change the QSPI. The card only starts if the QSPI already holds a complete boot chain that works with
this layout. Older Jetson Linux releases kept part of it on the SD card, so a board that only ever ran such a release does
not start this card. Before the first flash, ask the user which JetPack version the board last ran; on a running NVIDIA system
`head -1 /etc/nv_tegra_release` shows it. R32.7 is the matching series. If it is unknown, flash the card and watch the serial
console: no U-Boot output, or U-Boot not finding `extlinux.conf`, means the QSPI has to be updated.

## 3. Write the card over the network

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/jetson-flash-network.sh" -w ~/jetson-dev --dry-run
bash "${CLAUDE_SKILL_DIR}/scripts/jetson-flash-network.sh" -w ~/jetson-dev --yes
```

The image is copied into the board's memory. The board then restarts, and at the end of the shutdown, when nothing uses the card any
more, systemd hands over to `card-writer` in that memory. It checks the image, writes the card, reads it back and restarts.

- Do the dry run first, and again after any change to the scripts. It does everything except writing the card, restarts the
  board once and prints the log of `card-writer`.
- The real run erases the whole card: get the user's approval for it, and check first that nobody is using the board.
- Until the write starts nothing on the card changes, so a failure or a power cut brings the previous system back. After that,
  a power cut leaves a card that must be written in this computer. Tell the user not to unplug the board.
- The compressed image must fit in the board's memory; the script checks that.
- Run it in the background. The board is off the network for several minutes.

## 4. Write the card in this computer

Follow sections 4 and 5 of `yocto:yocto-flash` with `-w ~/jetson-dev`: find the card, get approval for that exact disk, then run
`flash-sd.sh`. The image is smaller than the card, so tools may say that the backup partition table is not at the end of
the disk; that is harmless. A card shown with size 0 may still be plugged in but unreadable: look for "Not Ready" in
`journalctl -k`, and have the user unplug and replug the whole reader.

## After either method

Wait for the board with `yocto:yocto-board-test` and `--reflashed`, and continue with `jetson:jetson-board-test`. The `jetson` SSH
alias needs the board's address: on the first boot, look for a new device on the network.

## 5. Updating the QSPI

Not tested in this project. It needs a USB cable from the board's micro-USB port to this computer and the board in recovery mode
(`lsusb -d 0955:` shows it). The unpacked `*.tegraflash.tar.gz` contains `doflash.sh`, whose `--spi-only` option writes only the QSPI.
An interrupted or wrong write leaves the board unable to start until it is flashed again in recovery mode. Do this only
after the user has asked for it, and never with `burnfuses.sh`: blown fuses cannot be undone.
