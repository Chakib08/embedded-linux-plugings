---
name: rpi-write-module
description: Raspberry Pi 4 additions to yocto-write-module - wrynose syntax, where code goes, device tree overlays and config.txt with meta-raspberrypi. Use when creating or modifying a recipe, bbappend, script or source code for the native Raspberry Pi image.
---

# Write a module for the Raspberry Pi 4

Extends `yocto:yocto-write-module`: load that skill for the layout and templates. These rules win where they differ.

- **Release:** wrynose. Local files need `S = "${UNPACKDIR}"`; for git sources leave `S` out.
- **Layer:** custom work goes in `~/rpi-dev/meta-custom-rpi`, never in `meta-raspberrypi`, `meta-openembedded` or
  `openembedded-core`.
- **Image:** add the package to `IMAGE_INSTALL` in `meta-custom-rpi/recipes-core/images/custom-rpi-image.bb`.
- **C code:** the target is 64-bit. `file` must report an ELF 64-bit ARM aarch64 binary.
- **Interfaces:** look up the variable for I2C, SPI, UART and other `config.txt` settings in
  `~/rpi-dev/meta-raspberrypi/docs/extra-build-config.md` rather than writing `config.txt` by hand.
- **Local settings:** `conf/templates/default/local.conf.sample` only reaches new build directories. Make the same change in the
  existing `build-raspberrypi4-64/conf/local.conf`, and tell the user.
