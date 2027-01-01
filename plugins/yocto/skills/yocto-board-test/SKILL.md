---
name: yocto-board-test
description: Test and validate on an embedded Linux board over SSH with the misc MCP server - wait for boot, refresh the host key after a flash, confirm the running image, check packages, services and logs. Use to validate a module or an image before or after flashing.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/wait-board.sh" *)
---

# Test on the board

The board is the `TARGET` of the workspace's `yocto-project.conf`, an alias in `~/.ssh/config`. Load the project's
`EXTENSION_SKILLS` too: they add checks. Run commands with the misc MCP server:

| Tool | Use |
|---|---|
| `mcp__misc__ssh_list_targets` | find the target name |
| `mcp__misc__ssh_board_info` | overview |
| `mcp__misc__ssh_exec` | run a command, returns `exit_code`, `stdout`, `stderr` |
| `mcp__misc__ssh_job_start` / `ssh_job_status` | long-running commands |
| `mcp__misc__ssh_write_file` / `ssh_read_file` | text files |

If the server is not connected: `claude mcp get misc`, and `docker start misc-mcp`. If it stays
unavailable, use `ssh -o BatchMode=yes <target> '<command>'` and say so in the report.

`ssh_upload` reads paths inside the MCP container, which does not see the host workspace. Copy build output
from the host instead, setting the mode: `ssh <target> 'cat > /tmp/x/foo && chmod 755 /tmp/x/foo' < foo`.

## Before flashing

Check the built package itself, unpacked into a temporary directory on the host:

```bash
IPK=$(find <build directory>/tmp/deploy/ipk -name 'foo_*.ipk')
cd "$(mktemp -d)" && ar x "$IPK" && ls && tar tvf data.tar.*    # files, modes, owners
tar xf data.tar.* && tar xOf control.tar.* ./control              # dependencies
```

If the board runs the same project, a userspace binary or script can then be tried on it
from a directory under `/tmp`. Do not install it on the root filesystem. Remove the directory afterwards.

## After flashing

1. Wait for the board, and accept its new host key:
   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/wait-board.sh" -w <workspace> --reflashed
   ```
   A new image generates new SSH host keys, so the old one is refused. `--reflashed` forgets the old key in
   `~/.ssh/known_hosts` and in the MCP container. Use it only right after a flash: at any other time a changed key is
   a warning to report to the user. The board may also have a new IP address; ask the user if it does not answer.
2. Confirm the image: the first line it prints must match the `imagename` printed by `yocto-image.sh`.
3. Let the boot settle: `systemctl is-system-running` (`starting` means wait; `degraded` means look at failed units).

## Checks

```bash
opkg list-installed | grep foo          # if opkg is present; otherwise check the files
systemctl is-enabled foo; systemctl status foo --no-pager
journalctl -u foo -b --no-pager
systemctl --failed --no-pager           # compare with a baseline from before the change
systemctl restart foo; echo $?
journalctl -b --no-pager | grep 'ordering cycle'   # systemd drops a job to break a cycle; it is not a failed unit
dmesg | grep -iE 'error|oops|segfault' | tail
```

Commands sent over SSH may not have `/usr/sbin` in their PATH: call such programs by their full path.

Record `systemctl --failed` before flashing, so that only new failures count against the change.
