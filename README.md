# embedded-linux-plugings

Claude Code plugins for embedded Linux development.

## rdkb

Agents and skills for Yocto RDK-B development on a Raspberry Pi 4 (`raspberrypi4-rdk-broadband`, kirkstone):
write a module, build it in Docker, flash the SD card and validate it on the board.

| Agent | Role |
|---|---|
| `rdkb:rdkb-developer` | Main agent: plans the work and runs the whole workflow |
| `rdkb:rdkb-coder` | Writes BitBake recipes, shell scripts and source code, and gets them building |
| `rdkb:rdkb-tester` | Validates packages and images, and tests on the board over SSH |

| Skill | What it does |
|---|---|
| `/rdkb:rdkb-fetch-build` | Fetch the sources with `repo` and build in the Docker container |
| `/rdkb:rdkb-write-module` | Conventions and templates for recipes, scripts and source code |
| `/rdkb:rdkb-flash` | Prepare the built image and put it on the board, over SSH or by flashing the SD card |
| `/rdkb:rdkb-board-test` | Wait for the board and run checks through the misc MCP server |

### Install

```
/plugin install rdkb --marketplace Chakib08/embedded-linux-plugings
```

From a local clone:

```bash
claude plugin marketplace add ~/embedded-linux-plugings
claude plugin install rdkb@embedded-linux-plugings
```

### Requirements

- Docker, and about 100 GB of disk for the workspace. Setup and source fetching are described in the
  `rdkb-fetch-build` skill, based on the [manifests README](https://github.com/Chakib08/manifests).
- [misc-mcp-server](https://github.com/Chakib08/misc-mcp-server) registered in Claude Code as `misc`.
- An SSH alias for the board in `~/.ssh/config`:

  ```
  Host rpi-rdkb
    HostName <board address>
    User root
  ```

### Updating over SSH

The skill checks the board first: if it runs RDK-B it is updated over SSH, otherwise you plug its SD card into this computer.

`rdkb-remote-flash.sh` updates the board without removing the SD card. It writes the image to a spare slot, starts it once,
and makes it permanent only if it is healthy; otherwise the board goes back to the previous image. It needs the
`rdkb-ab-update` recipe from [meta-custom-rdkb](https://github.com/Chakib08/meta-custom-rdkb), and `--setup` once per SD card.

### Flashing without sudo

`flash-rdk.sh` writes the SD card from a Docker container that is given only that disk, so your user must be in the
`docker` group. Claude asks for your approval of the exact disk before each flash.

### Use

```bash
claude --agent rdkb:rdkb-developer
```

Then describe the task, for example: "add a hello-claude module with a C program, a script and a service, build it,
flash it and test it on the board".

### Defaults

| Variable | Default |
|---|---|
| `RDKB_WORKSPACE` | `~/rdkb-dev` |
| `RDKB_CONTAINER` | `rdkb-env` |
| `MACHINE` | `raspberrypi4-rdk-broadband` |
| `MISC_MCP_CONTAINER` | `misc-mcp` |
