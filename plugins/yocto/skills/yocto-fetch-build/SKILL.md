---
name: yocto-fetch-build
description: Set up a Yocto workspace, fetch its sources with repo and build with BitBake inside a Docker container. Use to create a workspace, sync a manifest, or build a recipe or an image. The rpi, jetson and rdkb plugins add what is specific to each board.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/yocto-bitbake.sh" *)
---

# Fetch and build a Yocto project

Sources and builds live in a host directory mounted into a Docker container; edit on the host, build in the container.

## The workspace

`yocto-project.conf` at the top of a workspace describes it, and every script of this plugin reads it. List the workspaces
with `ls ~/*/yocto-project.conf`. The scripts take the workspace from `-w <dir>`, else `$YOCTO_WORKSPACE`, else the current
directory, else the only workspace in the home directory. If `EXTENSION_SKILLS` is set, load those skills too: they win over
this one where they differ.

| Key | Meaning |
|---|---|
| `PROJECT` | Short name |
| `CONTAINER` | Build container |
| `MACHINE`, `IMAGE` | What is built |
| `SETUP` | Script to source, relative to the workspace, that enters the build directory |
| `CUSTOM_LAYER` | Layer for custom work |
| `BUILD_DIR` | Optional, default `build-$MACHINE` |
| `TARGET`, `IMAGE_NAME_COMMAND` | SSH alias of the board, and the command that prints its running image |
| `EXTENSION_SKILLS` | Skills that add to the generic ones |

## Check what exists first

```bash
docker ps -a --format '{{.Names}} {{.Status}}'
ls ~/*/yocto-project.conf
df -h ~
```

A first build needs 50 to 140 GB of disk and can take hours.

## Set up a workspace

Each project plugin has the container, the manifest and the `yocto-project.conf` of its board:

| Plugin | Skill | Project |
|---|---|---|
| `rpi` | `rpi:rpi-fetch-build` | Raspberry Pi 4, native Yocto |
| `jetson` | `jetson:jetson-fetch-build` | NVIDIA Jetson Nano |
| `rdkb` | `rdkb:rdkb-fetch-build` | RDK-B on a Raspberry Pi 4 |

If the plugin is not installed, tell the user: `claude plugin install <plugin>@embedded-linux-plugings`.

On an existing workspace run `repo status` first and tell the user about local changes. Do not use `--force-sync`.

For another board or release, write a `yocto-project.conf` with the keys above, and check that the container meets the
release's host requirements (distribution, Python, GCC): old releases need an old container, and new releases a new one.

## Build

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/yocto-bitbake.sh" -w <workspace> foo                 # one recipe
bash "${CLAUDE_SKILL_DIR}/scripts/yocto-bitbake.sh" -w <workspace> -c cleansstate foo  # any bitbake arguments
bash "${CLAUDE_SKILL_DIR}/scripts/yocto-bitbake.sh" -w <workspace> <image>                   # full image
bash "${CLAUDE_SKILL_DIR}/scripts/yocto-bitbake.sh" -w <workspace> --shell 'bitbake-layers show-layers'
```

The wrapper starts the container, sources the project's `SETUP`, saves the full log, and prints a summary with the log path.
It refuses to start while another wrapped build is running, in any workspace. Run image builds in the background.

## When it fails

- Read the `log.do_<task>` file named in the `ERROR:` line. It is a container path: replace the mount point
  with the workspace path on the host.
- `Nothing PROVIDES`: wrong recipe name or layer missing, check `--shell 'bitbake-layers show-layers'`.
- Fetch errors on recipes with `SRCREV = "${AUTOREV}"` mean no network or missing credentials.
- A compiler that is killed means that memory ran out: lower `BB_NUMBER_THREADS` and `PARALLEL_MAKE` in `local.conf`.
- `local.conf` and `bblayers.conf` are created from the templates once. Later template changes do not reach an
  existing build directory.
- Do not delete `tmp`, `sstate-cache` or `downloads` to work around a failure without asking the user.

Outputs, in the build directory: `tmp/deploy/images/$MACHINE/` (images), `tmp/deploy/ipk/` (packages).
