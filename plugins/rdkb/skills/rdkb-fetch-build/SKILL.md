---
name: rdkb-fetch-build
description: RDK-B additions to yocto-fetch-build - the RDK-B container, manifest and workspace description. Use to set up an RDK-B workspace, sync its manifest, or build an RDK-B recipe or the rdk-generic-broadband-image.
---

# Fetch and build RDK-B

Extends `yocto:yocto-fetch-build`: load that skill for the build commands and for what to do when a build fails.
Based on https://github.com/Chakib08/manifests (main branch, README).

| | |
|---|---|
| Workspace | `~/rdkb-dev` |
| Container | `rdkb-env`, from `mohamedlaminek/yocto-rdk:ubuntu-20.04` (the README uses tag `1.0` and names it `rdk-env`) |
| Machine | `raspberrypi4-rdk-broadband` |
| Image | `rdk-generic-broadband-image` |

RDK-B is on kirkstone and builds in Ubuntu 20.04. Newer Yocto releases do not build in that container.

## Set up (only what is missing)

1. Container:
   ```bash
   mkdir -p ~/rdkb-dev
   docker pull mohamedlaminek/yocto-rdk:ubuntu-20.04
   docker run -d --name rdkb-env -v ~/rdkb-dev:/home/linuxuser/rdkb-dev \
       mohamedlaminek/yocto-rdk:ubuntu-20.04 sleep infinity
   ```
   The container user is uid 1000; the host user must match or the mount is not writable. `repo` also needs a git
   identity in the container, and the RDK Central remotes may need credentials: ask the user to
   set these up (for example `docker cp ~/.gitconfig rdkb-env:/home/linuxuser/`). Do not read or print `.netrc`.
2. Sources:
   ```bash
   docker exec rdkb-env bash -c 'cd ~/rdkb-dev &&
     repo init -u https://github.com/Chakib08/manifests -m custom-rdkb.xml -b main &&
     repo sync --no-clone-bundle --no-tags'
   ```
   The manifest pulls the `rdkb-2025q1-kirkstone` layers plus `meta-led` and `meta-custom-rdkb`.
3. Project description: `cp "${CLAUDE_SKILL_DIR}/../../profiles/rdkb.conf" ~/rdkb-dev/yocto-project.conf`

## Build

With the script of `yocto:yocto-fetch-build`:

```bash
yocto-bitbake.sh -w ~/rdkb-dev hello-claude                  # one recipe
yocto-bitbake.sh -w ~/rdkb-dev rdk-generic-broadband-image   # full image, 1 to 2 hours from scratch
```
