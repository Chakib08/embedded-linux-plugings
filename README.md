# embedded-linux-plugings

Claude Code plugins for embedded Linux development with Yocto: write a module, build it in Docker, flash the board and
validate it over SSH.

| Plugin | For |
|---|---|
| `yocto` | The base: agents, build wrapper, SD card flashing and board tests for any Yocto project, whatever its distro |
| `rpi` | Extension of `yocto` for a native Raspberry Pi 4 system (poky, Yocto 6.0 "wrynose", 64-bit) |
| `rdkb` | Extension of `yocto` for RDK-B on a Raspberry Pi 4 (kirkstone, `raspberrypi4-rdk-broadband`) |
| `jetson` | Extension of `yocto` for the NVIDIA Jetson Nano 4GB developer kit (poky, kirkstone, meta-tegra) |

Each extension depends on `yocto` and on no other extension: install only the boards you use.

## yocto

| Agent | Role |
|---|---|
| `yocto:yocto-developer` | Main agent: plans the work and runs the whole workflow |
| `yocto:yocto-coder` | Writes BitBake recipes, shell scripts and source code, and gets them building |
| `yocto:yocto-tester` | Validates packages and images, and tests on the board over SSH |

| Skill | What it does |
|---|---|
| `/yocto:yocto-fetch-build` | Set up a workspace, fetch the sources with `repo` and build in the Docker container |
| `/yocto:yocto-write-module` | Conventions and templates for recipes, scripts and source code |
| `/yocto:yocto-flash` | Prepare the built image and write the SD card in this computer |
| `/yocto:yocto-board-test` | Wait for the board and run checks through the misc MCP server |

## rpi

`rpi:rpi-developer` is the main agent for the Raspberry Pi 4; it works with the `yocto` coder and tester:

| Skill | What it adds |
|---|---|
| `/rpi:rpi-fetch-build` | Raspberry Pi container, manifest and workspace |
| `/rpi:rpi-write-module` | wrynose and meta-raspberrypi rules |
| `/rpi:rpi-flash` | Writes the whole card over the network, without removing it |
| `/rpi:rpi-board-test` | Temperature, power and boot configuration checks |

## rdkb

`rdkb:rdkb-developer` is the main agent for RDK-B; it works with the `yocto` coder and tester. Its skills only hold what is
specific to RDK-B, and win over the generic ones:

| Skill | What it adds |
|---|---|
| `/rdkb:rdkb-fetch-build` | RDK-B container, manifest and workspace |
| `/rdkb:rdkb-write-module` | kirkstone and CCSP rules, the RDK-B image |
| `/rdkb:rdkb-flash` | Updates over SSH, without removing the SD card |
| `/rdkb:rdkb-board-test` | Firewall, data model and update slot checks |

## jetson

`jetson:jetson-developer` is the main agent for the Jetson Nano; it works with the `yocto` coder and tester:

| Skill | What it adds |
|---|---|
| `/jetson:jetson-fetch-build` | Jetson container, meta-tegra manifest and workspace |
| `/jetson:jetson-write-module` | kirkstone, kernel 4.9 and CUDA rules |
| `/jetson:jetson-flash` | Card image from the meta-tegra build, written over the network or with the card in this PC, and the boot firmware in QSPI |
| `/jetson:jetson-board-test` | GPU, power mode, temperature and serial console checks |

## Install

```bash
claude plugin marketplace add Chakib08/embedded-linux-plugings   # or the path of a local clone
claude plugin install yocto@embedded-linux-plugings
claude plugin install rpi@embedded-linux-plugings                # optional, also installs yocto
claude plugin install rdkb@embedded-linux-plugings               # optional, also installs yocto
claude plugin install jetson@embedded-linux-plugings             # optional, also installs yocto
```

## Requirements

- Docker, with your user in the `docker` group, and 50 to 140 GB of disk per workspace.
- [misc-mcp-server](https://github.com/Chakib08/misc-mcp-server) registered in Claude Code as `misc`.
- An SSH alias in `~/.ssh/config` for each board:

  ```
  Host rpi
    HostName <board address>
    User root
    IdentityFile ~/.ssh/<your key>    # only if the board asks for one
  ```

## Use

```bash
claude --agent yocto:yocto-developer
claude --agent rpi:rpi-developer
claude --agent rdkb:rdkb-developer
claude --agent jetson:jetson-developer
```

Then describe the task, for example: "add a hello module with a C program, a script and a service, build it,
flash it and test it on the board".

## Workspaces

A workspace is a directory with the sources, the builds and a `yocto-project.conf` that describes the project. The fetch
skills create it from a profile:

| Profile | Workspace | Sources |
|---|---|---|
| [rpi.conf](plugins/rpi/profiles/rpi.conf) | `~/rpi-dev` | [manifests, branch rpi-wrynose](https://github.com/Chakib08/manifests/tree/rpi-wrynose) |
| [rdkb.conf](plugins/rdkb/profiles/rdkb.conf) | `~/rdkb-dev` | [manifests, branch main](https://github.com/Chakib08/manifests) |
| [jetson.conf](plugins/jetson/profiles/jetson.conf) | `~/jetson-dev` | [manifests, branch jetson-nano-kirkstone](https://github.com/Chakib08/manifests/tree/jetson-nano-kirkstone) |

For another board, copy a profile and change it. An extension plugin like `rpi` names its skills in `EXTENSION_SKILLS`.

## Flashing

`flash-sd.sh` writes the SD card without sudo, from a Docker container that is given only that disk. Claude asks for your
approval of the exact disk before each flash.

`rpi-flash-network.sh` rewrites the whole card of a running Raspberry Pi 4 without removing it. The board restarts once into
a small system in memory, which writes the image and reads it back. `--dry-run` does everything except the write. Keep the
board powered: once the write starts, the old system is gone.

`jetson-flash-network.sh` does the same on a running Jetson Nano. The write happens at the end of the shutdown, from the
board's memory, so nothing on the card changes before it.

RDK-B boards can also be updated over SSH: the skill checks the board first. `rdkb-remote-flash.sh` writes the image to a
spare slot, starts it once, and makes it permanent only if it is healthy; otherwise the board goes back to the previous
image. It needs the `rdkb-ab-update` recipe from [meta-custom-rdkb](https://github.com/Chakib08/meta-custom-rdkb), and
`--setup` once per SD card.
