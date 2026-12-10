#!/bin/bash
# Build the Linux kernel for the Overo + Tobi inside the Docker build environment.
#
#   scripts/get-linux.sh                # once: fetch the source (see configs/linux.version)
#   scripts/build-linux.sh              # zImage, the Overo device trees, modules
#   scripts/build-linux.sh menuconfig   # any other make target, in the same build tree
#
# Source and build tree live on the case-sensitive volume $LINUX_WORK (see linux-common.sh).
# Config: omap2plus_defconfig plus our changes in configs/linux-overo.config. The merge runs
# only for a new build tree; after editing linux-overo.config, delete $LINUX_WORK/build/.config.
#
# Results in out/linux/ (safe on any filesystem):
#   boot/zImage, boot/omap3-overo-tobi.dtb, boot/omap3-overo-storm-tobi.dtb
#   modules.tar.gz     lib/modules/<version>/, to unpack into the root filesystem
#   config, release    the full .config and the kernel version string
set -euo pipefail
. "$(dirname "$0")/linux-common.sh"
require_case_sensitive

IMAGE=gumstix27-build
DTBS="ti/omap/omap3-overo-tobi.dtb ti/omap/omap3-overo-storm-tobi.dtb"
[ -f "$LINUX_WORK/linux/Makefile" ] || { echo "No kernel source in $LINUX_WORK/linux: run scripts/get-linux.sh" >&2; exit 1; }

docker build -q -t "$IMAGE" "$REPO/docker" > /dev/null

TARGET=${1:-all}
docker run --rm -it -v "$REPO:/work" -v "$LINUX_WORK:/kwork" -w /kwork/linux "$IMAGE" bash -c "
  set -e
  git config --global --add safe.directory '*'
  B=/kwork/build
  # LOCALVERSION= (set, empty): no git-based suffix. Our patches are applied as uncommitted
  # changes, so the kernel would otherwise call itself 6.18.67-overo-dirty; they are tracked
  # in the repo instead (patches/linux/).
  K=\"make -s -j\$(nproc) O=\$B LOCALVERSION=\"
  if [ ! -f \$B/.config ]; then
    \$K omap2plus_defconfig
    scripts/kconfig/merge_config.sh -m -O \$B \$B/.config /work/configs/linux-overo.config > /dev/null
    \$K olddefconfig
  fi
  if [ $TARGET = all ]; then
    \$K zImage modules $DTBS
    rm -rf /kwork/modules /work/out/linux
    \$K INSTALL_MOD_PATH=/kwork/modules INSTALL_MOD_STRIP=1 modules_install
    mkdir -p /work/out/linux/boot
    cp \$B/arch/arm/boot/zImage /work/out/linux/boot/
    for d in $DTBS; do cp \$B/arch/arm/boot/dts/\$d /work/out/linux/boot/; done
    tar -C /kwork/modules -czf /work/out/linux/modules.tar.gz lib
    cp \$B/.config /work/out/linux/config
    \$K kernelrelease > /work/out/linux/release
  else
    \$K $TARGET
  fi
"

if [ "$TARGET" = all ]; then
  echo "Kernel $(cat "$REPO/out/linux/release")"
  ls -l "$REPO/out/linux" "$REPO/out/linux/boot"
fi
