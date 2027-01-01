---
name: rdkb-write-module
description: RDK-B additions to yocto-write-module - kirkstone syntax, where RDK-B code goes, CCSP components and the RDK-B image. Use when creating or modifying a recipe, bbappend, script or source code for RDK-B.
---

# Write an RDK-B module

Extends `yocto:yocto-write-module`: load that skill for the layout and templates. These rules win where they differ.

- **Release:** kirkstone. Local files need `S = "${WORKDIR}"`; `UNPACKDIR` does not exist.
- **Layer:** custom work goes in `~/rdkb-dev/meta-custom-rdkb` (or another custom layer such as `meta-led`), never in the
  upstream `meta-rdk*`, `meta-cmf*` or `openembedded-core` layers.
- **Syntax:** some RDK layers still contain old `_append` code and a compatibility shim; do not copy it into new recipes.
- **CCSP component:** copy the dependencies and flags of a similar recipe in `meta-rdk-broadband/recipes-ccsp`.
- **C code:** the target is 32-bit ARM, so `long` and `size_t` are 32 bits. `file` must report an ELF 32-bit ARM binary.

Add a module to the image in `meta-custom-rdkb/recipes-core/images/rdk-generic-broadband-image.bbappend`:

```bitbake
IMAGE_INSTALL:append = " foo"
```

Several layers may each have this bbappend; they all apply.
