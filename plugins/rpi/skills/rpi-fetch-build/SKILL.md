---
name: rpi-fetch-build
description: Raspberry Pi 4 additions to yocto-fetch-build - the native Yocto manifest, container and workspace description. Use to set up a Raspberry Pi workspace, sync its manifest, or build a recipe or the custom-rpi-image.
---

# Fetch and build for the Raspberry Pi 4

Extends `yocto:yocto-fetch-build`: load that skill for the build commands and for what to do when a build fails.

| | |
|---|---|
| Workspace | `~/rpi-dev` |
| Container | `yocto-env`, Ubuntu 24.04 |
| Release | Yocto 6.0 "wrynose", distro `poky`, with meta-raspberrypi |
| Machine | `raspberrypi4-64` |
| Image | `custom-rpi-image` |
| Sources | branch `rpi-wrynose` of https://github.com/Chakib08/manifests |

## Set up (only what is missing)

1. Container, only if missing. Its Dockerfile is in https://github.com/Chakib08/dockerfiles:
   ```bash
   mkdir -p ~/rpi-dev
   docker build -t yocto-build:ubuntu-24.04 -f yocto-ubuntu-24.04.dockerfile .
   docker run -d --name yocto-env -v ~/rpi-dev:/home/linuxuser/rpi-dev yocto-build:ubuntu-24.04
   docker exec yocto-env git config --global user.name yocto
   docker exec yocto-env git config --global user.email yocto@localhost
   ```
   The container user is uid 1000; for another host user, build with `--build-arg UID=$(id -u)`.
2. Sources, only if missing or the user asks to sync:
   ```bash
   docker exec yocto-env bash -c 'cd ~/rpi-dev &&
     repo init -u https://github.com/Chakib08/manifests -m rpi.xml -b rpi-wrynose &&
     repo sync --no-clone-bundle --no-tags'
   ```
3. Project description: `cp "${CLAUDE_SKILL_DIR}/../../profiles/rpi.conf" ~/rpi-dev/yocto-project.conf`
4. SSH access: from a private address `ssh root@<board>` needs no password and no key. Other addresses need a key: to allow
   some, put the public keys in `~/rpi-dev/authorized_keys` before building the image. Never commit that file.


On an existing workspace run `repo status` first and tell the user about local changes. Do not use `--force-sync`.

## Build

With the script of `yocto:yocto-fetch-build`:

```bash
yocto-bitbake.sh -w ~/rpi-dev foo                 # one recipe
yocto-bitbake.sh -w ~/rpi-dev custom-rpi-image    # full image
```
