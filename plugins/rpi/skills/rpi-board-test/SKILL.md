---
name: rpi-board-test
description: Raspberry Pi 4 additions to yocto-board-test - the running image name, throttling, temperature and boot configuration checks. Use to validate a module or an image on the native Raspberry Pi board.
---

# Test on the Raspberry Pi 4

Extends `yocto:yocto-board-test`: load that skill for the tools, the package checks and `wait-board.sh`.

The board is `rpi`, user `root`. `/etc/image-name` is the running image. Login from the home network needs no password and no
key. Every flash makes a new host key: use `wait-board.sh --reflashed` right after one.

Additional checks:

```bash
cat /etc/image-name
tr -d '\0' < /proc/device-tree/model; echo
cat /sys/class/thermal/thermal_zone0/temp     # thousandths of a degree
dmesg | grep -iE 'under-?voltage|throttl'     # a weak power supply
cat /boot/config.txt | grep -vE '^#|^$'       # firmware settings in use
ip -br addr
systemctl --failed --no-pager
```
