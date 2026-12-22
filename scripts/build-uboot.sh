#!/bin/bash
# Build U-Boot (submodule u-boot/: branch overo-2027 of the fork, current U-Boot with the Overo
# brought back on driver model, patches/u-boot/) inside the Docker build environment.
# Results in out/u-boot/:
#   MLO, u-boot.img   the normal pair: boot ROM loads MLO (SPL), which loads u-boot.img
#   u-boot.bin        raw U-Boot with its device tree, for chainloading from another U-Boot
#                     (fatload mmc 0 0x80800000 u-boot.bin; go 0x80800000)
#   xloader/u-boot.bin  the same U-Boot linked at 0x80008000, where the 2011 X-Loader in the
#                     board's NAND loads and starts "u-boot.bin" from the card's FAT partition.
#                     Put it on a card as u-boot.bin and the board boots it directly, NAND untouched.
#
#   scripts/build-uboot.sh            # build
#   scripts/build-uboot.sh menuconfig # any other make target, run in the same build tree
#
# After changing the submodule or configs/omap3_overo_defconfig, remove out/build/u-boot*:
# an existing .config there is reused as is.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
IMAGE=gumstix27-build
DEFCONFIG=omap3_overo_defconfig

[ -f "$REPO/u-boot/Makefile" ] || { echo "u-boot/ submodule is missing: git submodule update --init" >&2; exit 1; }

docker build -q -t "$IMAGE" "$REPO/docker" > /dev/null

TARGET=${1:-all}
# Build out of tree (O=) so the submodule stays clean.
docker run --rm -it -v "$REPO:/work" -w /work/u-boot "$IMAGE" bash -c "
  set -e
  # The repo is owned by your Mac user and the container runs as root: let git read it.
  git config --global --add safe.directory '*'
  # File owners and inode numbers seen through Docker differ from what git recorded on the Mac,
  # so every file looks modified and the version gets -dirty. Refresh a throwaway copy of the
  # index (git re-checks contents); the index on the Mac is left untouched.
  cp \"\$(git rev-parse --git-dir)/index\" /tmp/git-index
  export GIT_INDEX_FILE=/tmp/git-index
  git update-index -q --refresh || true
  [ -f /work/out/build/u-boot/.config ] || make -s O=/work/out/build/u-boot $DEFCONFIG
  make -s -j\$(nproc) O=/work/out/build/u-boot $TARGET
  if [ $TARGET = all ]; then
    B=/work/out/build/u-boot-xloader
    [ -f \$B/.config ] || make -s O=\$B $DEFCONFIG
    sed -i 's/^CONFIG_TEXT_BASE=.*/CONFIG_TEXT_BASE=0x80008000/' \$B/.config
    make -s O=\$B olddefconfig
    make -s -j\$(nproc) O=\$B u-boot.bin
  fi
"

if [ "$TARGET" = all ]; then
  mkdir -p "$REPO/out/u-boot"
  mkdir -p "$REPO/out/u-boot/xloader"
  cp "$REPO/out/build/u-boot/"{MLO,u-boot.img,u-boot.bin} "$REPO/out/u-boot/"
  cp "$REPO/out/build/u-boot-xloader/u-boot.bin" "$REPO/out/u-boot/xloader/"
  ls -lR "$REPO/out/u-boot"
fi
