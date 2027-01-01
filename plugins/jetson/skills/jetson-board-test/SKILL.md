---
name: jetson-board-test
description: Jetson Nano additions to yocto-board-test - the serial console, and module, GPU, power mode, temperature and boot firmware checks. Use to validate a module or an image on the Jetson board.
---

# Test on the Jetson Nano

Extends `yocto:yocto-board-test`: load that skill for the tools, the package checks and `wait-board.sh`.

The board is `jetson`, user `root`. `/etc/image-name` holds the running image. From a private address SSH needs no password and
no key. The board gets its address by DHCP over Ethernet: if `jetson` does not answer, look for it on the network before
deciding that it did not start.

Additional checks:

```bash
tr -d '\0' < /proc/device-tree/model; echo     # NVIDIA Jetson Nano Developer Kit
uname -r                                       # 4.9, linux-tegra
lsmod | grep nvgpu                             # GPU driver
/usr/sbin/nvpmodel -q                          # power mode, if installed: 10 W or 5 W
cat /sys/class/thermal/thermal_zone*/temp      # thousandths of a degree
dmesg | grep -iE 'over-?current|throttl|soctherm' | tail
df -h / ; findmnt -no SOURCE /                 # must be the APP partition of mmcblk0
```

On the Sato image, also check the desktop, then ask the user whether it shows on the screen:

```bash
systemctl status xserver-nodm --no-pager       # X server and desktop session
ps w | grep -E 'Xorg|matchbox' | grep -v grep
grep -E '\(EE\)|NVIDIA' /var/log/Xorg.0.log      # must use the NVIDIA driver
```

The tools of these images are BusyBox ones: write `head -n 5`, not `head -5`. The kernel creates an unused `dummy0` port, which the
images tell systemd-networkd to ignore. Errors about `imx219` only mean that no camera is connected, and "Failed to get cgroup ID"
comes from the old kernel.

The power mode matters for the supply: a micro-USB supply that is too weak makes the board restart under load. The 10 W mode
wants the barrel connector with jumper J48.

If the board does not answer at all after a flash, the serial console tells where it stopped: header J50 on the carrier board
B01, J44 on A02, 3.3 V, 115200 baud. Nothing after the first boot stage points to the boot firmware in QSPI, see `jetson:jetson-flash`.
