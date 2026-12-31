---
name: rdk-image
description: Prepare the RDK-B image for flashing - copies the built .wic.bz2 from the Yocto deploy directory to the home directory and decompresses it to rdk-generic-broadband-image.wic. Use after a successful image build and before flash-rdk.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/rdk-image.sh" *)
---

# Prepare the image

Name the packages the image must contain, so that a stale or incomplete image is caught before flashing:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/rdk-image.sh" hello-claude
```

The script checks the image manifest for those packages, then replaces
`~/rdk-generic-broadband-image-raspberrypi4-rdk-broadband.wic.bz2` and `~/rdk-generic-broadband-image.wic`.
The old files are kept if anything fails. Override the workspace with `RDKB_WORKSPACE`.

Check that the build time it prints is the build you just made: a no-op bitbake leaves the old image in place.
Keep the printed `imagename`: the tester compares it with `/version.txt` on the board.

Next: the `flash-rdk` skill.
