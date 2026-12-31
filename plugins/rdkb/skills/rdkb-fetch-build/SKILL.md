---
name: rdkb-fetch-build
description: Fetch the RDK-B sources with repo and build with BitBake inside the Yocto Docker container. Use to set up a workspace, sync the manifest, or build a recipe or the rdk-generic-broadband-image.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-bitbake.sh" *)
---

# Fetch and build RDK-B

Based on https://gitlab.com/rdkb-dev/manifests (README). Sources and builds live in a host directory
mounted into a Docker container; edit on the host, build in the container.

| | Default |
|---|---|
| Host workspace | `~/rdkb-dev` |
| Container | `rdkb-env` |
| Image | `mohamedlaminek/yocto-rdk:ubuntu-20.04` (the README uses tag `1.0` and names it `rdk-env`) |
| Machine | `raspberrypi4-rdk-broadband` |
| Build directory | `~/rdkb-dev/build-raspberrypi4-rdk-broadband` |

## Check what exists first

```bash
docker ps -a --filter name=rdkb-env
ls -d ~/rdkb-dev/.repo ~/rdkb-dev/meta-custom-rdkb ~/rdkb-dev/build-*
df -h ~/rdkb-dev
```

If all three exist, skip to **Build**. A first build needs roughly 100 GB of disk and takes hours.

## Container (only if missing)

```bash
mkdir -p ~/rdkb-dev
docker pull mohamedlaminek/yocto-rdk:ubuntu-20.04
docker run -d --name rdkb-env -v ~/rdkb-dev:/home/linuxuser/rdkb-dev \
    mohamedlaminek/yocto-rdk:ubuntu-20.04 sleep infinity
```

The container user is uid 1000; the host user must match or the mount is not writable. `repo` also needs a git
identity in the container, and the GitLab or RDK Central remotes may need credentials: ask the user to
set these up (for example `docker cp ~/.gitconfig rdkb-env:/home/linuxuser/`). Do not read or print `.netrc`.

## Fetch sources (only if missing, or the user asks to sync)

```bash
docker exec rdkb-env bash -c 'cd ~/rdkb-dev &&
  repo init -u https://gitlab.com/meta1601722/manifests -m custom-rdkb.xml -b main &&
  repo sync --no-clone-bundle --no-tags'
```

On an existing workspace run `repo status` first and tell the user about local changes. Do not use
`--force-sync`. The manifest pulls the `rdkb-2025q1-kirkstone` layers plus `meta-led` and `meta-custom-rdkb`.

## Build

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-bitbake.sh" hello-claude                 # one recipe
bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-bitbake.sh" -c cleansstate hello-claude  # any bitbake arguments
bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-bitbake.sh" rdk-generic-broadband-image  # full image
bash "${CLAUDE_SKILL_DIR}/scripts/rdkb-bitbake.sh" --shell 'bitbake-layers show-layers'  # other tools
```

The wrapper starts the container, sources `meta-custom-rdkb/setup-environment`, saves the full log, and
prints a summary with the log path. It refuses to start while another wrapped build is running.
Run image builds in the background. Override defaults with `RDKB_WORKSPACE`, `RDKB_CONTAINER`, `MACHINE`.

By hand, from inside the container (`docker exec -it rdkb-env bash`):

```bash
cd ~/rdkb-dev
MACHINE=raspberrypi4-rdk-broadband source meta-custom-rdkb/setup-environment
bitbake rdk-generic-broadband-image
```

## When it fails

- Read the `log.do_<task>` file named in the `ERROR:` line. It is a container path: replace
  `/home/linuxuser/rdkb-dev` with `~/rdkb-dev` on the host.
- `Nothing PROVIDES`: wrong recipe name or layer missing, check `--shell 'bitbake-layers show-layers'`.
- Fetch errors on recipes with `SRCREV = "${AUTOREV}"` mean no network or missing credentials.
- Do not delete `tmp`, `sstate-cache` or `downloads` to work around a failure without asking the user.

Outputs: `tmp/deploy/images/raspberrypi4-rdk-broadband/` (images), `tmp/deploy/ipk/` (packages).
