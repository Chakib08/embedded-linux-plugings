# embedded-linux-plugings

Claude Code plugins for embedded Linux development with Yocto: write a module, build it in Docker, flash the board and
validate it over SSH.

| Plugin | For |
|---|---|
| `yocto` | Any Yocto project. Includes a native Raspberry Pi 4 project (Yocto 6.0 "wrynose", 64-bit) |
| `rdkb` | Extension of `yocto` for RDK-B on a Raspberry Pi 4 (kirkstone, `raspberrypi4-rdk-broadband`) |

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
| `/yocto:yocto-flash` | Prepare the built image and write the SD card, over the network or in this computer |
| `/yocto:yocto-board-test` | Wait for the board and run checks through the misc MCP server |

## rdkb

`rdkb:rdkb-developer` is the main agent for RDK-B; it works with the `yocto` coder and tester. Its skills only hold what is
specific to RDK-B, and win over the generic ones:

| Skill | What it adds |
|---|---|
| `/rdkb:rdkb-fetch-build` | RDK-B container, manifest and workspace |
| `/rdkb:rdkb-write-module` | kirkstone and CCSP rules, the RDK-B image |
| `/rdkb:rdkb-flash` | Updates over SSH, without removing the SD card |
| `/rdkb:rdkb-board-test` | Firewall, data model and update slot checks |

## Install

```bash
claude plugin marketplace add Chakib08/embedded-linux-plugings   # or the path of a local clone
claude plugin install yocto@embedded-linux-plugings
claude plugin install rdkb@embedded-linux-plugings               # optional, also installs yocto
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
claude --agent rdkb:rdkb-developer
```

Then describe the task, for example: "add a hello-claude module with a C program, a script and a service, build it,
flash it and test it on the board".

## Workspaces

A workspace is a directory with the sources, the builds and a `yocto-project.conf` that describes the project. The fetch
skills create it from a profile:

| Profile | Workspace | Sources |
|---|---|---|
| [rpi.conf](plugins/yocto/profiles/rpi.conf) | `~/rpi-dev` | [manifests, branch rpi-wrynose](https://github.com/Chakib08/manifests/tree/rpi-wrynose) |
| [rdkb.conf](plugins/rdkb/profiles/rdkb.conf) | `~/rdkb-dev` | [manifests, branch main](https://github.com/Chakib08/manifests) |

For another board, copy a profile and change it. An extension plugin like `rdkb` names its skills in `EXTENSION_SKILLS`.

## Flashing

`flash-sd.sh` writes the SD card without sudo, from a Docker container that is given only that disk. Claude asks for your
approval of the exact disk before each flash.

`flash-over-network.sh` rewrites the whole card of a running Raspberry Pi 4 without removing it. The board restarts once into
a small system in memory, which writes the image and reads it back. `--dry-run` does everything except the write. Keep the
board powered: once the write starts, the old system is gone.

RDK-B boards can also be updated over SSH: the skill checks the board first. `rdkb-remote-flash.sh` writes the image to a
spare slot, starts it once, and makes it permanent only if it is healthy; otherwise the board goes back to the previous
image. It needs the `rdkb-ab-update` recipe from [meta-custom-rdkb](https://github.com/Chakib08/meta-custom-rdkb), and
`--setup` once per SD card.
