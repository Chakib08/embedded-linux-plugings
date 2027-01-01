---
name: jetson-write-module
description: Jetson Nano additions to yocto-write-module - kirkstone syntax, kernel 4.9 limits, where code goes, and CUDA and GPU packages of meta-tegra. Use when creating or modifying a recipe, bbappend, script or source code for the Jetson.
---

# Write a module for the Jetson Nano

Extends `yocto:yocto-write-module`: load that skill for the layout and templates. These rules win where they differ.

- **Release:** kirkstone. Local files need `S = "${WORKDIR}"`; `UNPACKDIR` does not exist.
- **Postprocess commands:** `ROOTFS_POSTPROCESS_COMMAND` entries need a `;` after each name.
- **Layer:** custom work goes in `~/jetson-dev/meta-custom-jetson`, never in `meta-tegra` or the other upstream layers.
- **C code:** the target is 64-bit ARM (`aarch64`).
- **Kernel:** `linux-tegra` 4.9. Newer kernel interfaces are missing: check before using recent system calls, eBPF or the
  newer GPIO character device ABI. Extend it with a `linux-tegra_%.bbappend` and a configuration fragment.
- **CUDA:** `inherit cuda` in the recipe. This release has CUDA 10.2, which needs GCC 8; the class selects it. The GPU is a
  Maxwell (`sm_53`).
- **Proprietary libraries** come from meta-tegra recipes. Do not copy NVIDIA binaries into the layer: the repository is public.

Add a module to the image in `meta-custom-jetson/recipes-core/images/custom-jetson-image.bb`, in `IMAGE_INSTALL:append`. The root
filesystem must still fit in `ROOTFSPART_SIZE`; CUDA packages need a larger one.
