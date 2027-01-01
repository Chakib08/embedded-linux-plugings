---
name: jetson-fetch-build
description: Jetson Nano additions to yocto-fetch-build - the meta-tegra manifest, container and workspace description. Use to set up a Jetson workspace, sync its manifest, or build a recipe or the custom-jetson-image (console) or custom-jetson-image-sato (desktop).
---

# Fetch and build for the Jetson Nano

Extends `yocto:yocto-fetch-build`: load that skill for the build commands and for what to do when a build fails.

| | |
|---|---|
| Workspace | `~/jetson-dev` |
| Container | `jetson-env`, Ubuntu 22.04, from https://github.com/Chakib08/dockerfiles |
| Sources | https://github.com/Chakib08/manifests, branch `jetson-nano-kirkstone`, `jetson-nano.xml` |
| Machine | `jetson-nano-devkit` (4GB kit, P3450 A02 and B01) |
| Images | `custom-jetson-image` (console), `custom-jetson-image-sato` (the same plus the Sato desktop, `-dev` packages and a compiler) |

The original Jetson Nano is stuck on Yocto 4.0 "kirkstone" with Jetson Linux R32.7.x and kernel 4.9: newer meta-tegra branches,
and plain `kirkstone`, only support Orin. Do not move one layer to a newer branch. Other boards of the same meta-tegra
branch are `jetson-nano-2gb-devkit` and `jetson-nano-devkit-emmc` (flashed over USB); they are untested here. An Orin Nano needs
another manifest.

## Set up (only what is missing)

1. Container:
   ```bash
   mkdir -p ~/jetson-dev
   docker build -t yocto-build:ubuntu-22.04 -f yocto-ubuntu-22.04.dockerfile .
   docker run -d --name jetson-env -v ~/jetson-dev:/home/linuxuser/jetson-dev yocto-build:ubuntu-22.04
   docker exec jetson-env git config --global user.name yocto
   docker exec jetson-env git config --global user.email yocto@localhost
   ```
2. Sources:
   ```bash
   docker exec jetson-env bash -c 'cd ~/jetson-dev &&
     repo init -u https://github.com/Chakib08/manifests -m jetson-nano.xml -b jetson-nano-kirkstone &&
     repo sync --no-clone-bundle --no-tags'
   ```
3. Project description: `cp "${CLAUDE_SKILL_DIR}/../../profiles/jetson.conf" ~/jetson-dev/yocto-project.conf`

## Build

With the script of `yocto:yocto-fetch-build`:

```bash
yocto-bitbake.sh -w ~/jetson-dev <recipe>                   # one recipe
yocto-bitbake.sh -w ~/jetson-dev custom-jetson-image        # console image
yocto-bitbake.sh -w ~/jetson-dev custom-jetson-image-sato   # desktop image, far longer the first time
```

The image build produces `*.tegraflash.tar.gz`, not a `.wic`: skill `jetson:jetson-flash` turns it into an SD card image.
`ROOTFSPART_SIZE` and `TEGRAFLASH_SDCARD_SIZE` in `local.conf` set the size of the root filesystem and of that image;
the Sato recipe sets its own, larger ones.

The scripts of the other skills work on the console image. Put `YOCTO_IMAGE=custom-jetson-image-sato` in front of them for the
desktop.
