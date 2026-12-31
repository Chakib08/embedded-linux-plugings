---
name: rdkb-write-module
description: Conventions and templates for writing an RDK-B module in a Yocto kirkstone layer - BitBake recipe, C source, shell script, systemd service, kernel module, and adding it to the image. Use when creating or modifying a recipe, bbappend, script or source code for RDK-B.
---

# Write an RDK-B module

## Layout

Custom work goes in `~/rdkb-dev/meta-custom-rdkb` (or another custom layer such as `meta-led`), never in the
upstream `meta-rdk*`, `meta-cmf*` or `openembedded-core` layers: change those with a `.bbappend`.

```
meta-custom-rdkb/
├── recipes-<area>/<module>/
│   ├── <module>_1.0.bb
│   └── files/            # sources, scripts, units for small modules
└── recipes-core/images/rdk-generic-broadband-image.bbappend
```

`layer.conf` matches `recipes-*/*/*.bb`, so keep exactly that depth. Larger code gets its own git repository
with a pinned `SRCREV` (not `AUTOREV`, which needs the network at every parse and is not reproducible).

## Recipe template (C program + script + service)

```bitbake
SUMMARY = "One line"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://foo.c \
           file://foo.sh \
           file://foo.service \
"

S = "${WORKDIR}"

inherit systemd

SYSTEMD_SERVICE:${PN} = "foo.service"

do_compile() {
    ${CC} ${CFLAGS} ${CPPFLAGS} -Wall -Wextra ${S}/foo.c -o ${B}/foo ${LDFLAGS}
}

do_install() {
    install -d ${D}${bindir} ${D}${systemd_system_unitdir}
    install -m 0755 ${B}/foo ${D}${bindir}/foo
    install -m 0755 ${S}/foo.sh ${D}${bindir}/foo.sh
    install -m 0644 ${S}/foo.service ${D}${systemd_system_unitdir}/foo.service
}
```

Service that runs once at boot (`foo.service`):

```ini
[Unit]
Description=One line
# Run after the boot target is reached: a oneshot ordered before it would delay the boot
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/usr/bin/foo.sh
# A oneshot has no start timeout by default
TimeoutStartSec=30

[Install]
WantedBy=multi-user.target
```

For a daemon use `Type=simple` with `Restart=on-failure`, and order it after the services it needs.

- kirkstone syntax: `VAR:append`, `VAR:${PN}`, `do_install:append()`. Some RDK layers still
  contain old `_append` code and a compatibility shim; do not copy it into new recipes.
- `${LDFLAGS}` is required, otherwise the `ldflags` QA check fails.
- List non-default install paths in `FILES:${PN}`, and tools used by scripts in `RDEPENDS:${PN}`.
- CMake or Autotools projects: `inherit cmake` / `inherit autotools` instead of custom tasks.
- Kernel module: `inherit module`, a kbuild `Makefile` with `modules`/`modules_install` targets using
  `KERNEL_SRC`, and `KERNEL_MODULE_AUTOLOAD += "foo"` to load it at boot.
- CCSP component: copy the dependencies and flags of a similar recipe in `meta-rdk-broadband/recipes-ccsp`.

## Add it to the image

```bitbake
# recipes-core/images/rdk-generic-broadband-image.bbappend
IMAGE_INSTALL:append = " foo"
```

The leading space matters. Several layers may each have this bbappend; they all apply.

## Shell scripts

The board's `/bin/sh` is BusyBox. Write POSIX `sh` (no arrays, `[[ ]]` or `local -a`), quote every variable,
return meaningful exit codes, and send errors to stderr. Check with `sh -n`, and `shellcheck` if installed.

## C code

Target is 32-bit ARM: use `%zu`, `PRIu64` and fixed-width types. Check every return value, build cleanly with
`-Wall -Wextra`, print errors to stderr and return non-zero on failure. A service logs to stdout, which goes to journald.

## Verify the package

After building with the `rdkb-fetch-build` skill:

```bash
cd ~/rdkb-dev/build-raspberrypi4-rdk-broadband/tmp
find deploy/ipk -name 'foo_*.ipk'
find work/*/foo/*/packages-split/foo -type f
file work/*/foo/*/image/usr/bin/foo      # must be ELF 32-bit ARM
```
