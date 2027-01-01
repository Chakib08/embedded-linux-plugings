---
name: rdkb-board-test
description: RDK-B additions to yocto-board-test - the running image name, firewall, CCSP data model and update slot checks. Use to validate a module or an image on the RDK-B board.
---

# Test on the RDK-B board

Extends `yocto:yocto-board-test`: load that skill for the tools, the package checks and `wait-board.sh`.

The board is `rpi-rdkb`, user `root`. `imagename` in `/version.txt` is the running image. After an update over SSH the host key
does not change: use `--reflashed` only after flashing the SD card.

Additional checks:

```bash
systemctl is-active iptables ip6tables        # the firewall must have loaded
/usr/sbin/iptables -S | wc -l
dmcli eRT getv Device.DeviceInfo.ModelName    # CCSP data model
/usr/sbin/rdkb-ab status                      # running and default update slot
```

`dmcli` can return 1 even when it works: check its output for `Execution succeed`, not its exit code.

Many units can fail on this reference image for unrelated reasons. systemd also breaks an ordering cycle at boot, usually
by dropping `coredump-upload.path`; it could drop a firewall service instead. Compare with a baseline from before the
change.
