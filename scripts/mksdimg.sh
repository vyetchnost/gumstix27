#!/bin/bash
# Build a raw SD card image for Gumstix Overo (OMAP3) from the 2012 Angstrom release.
# Usage: mksdimg.sh <dir with MLO,u-boot.bin,uImage> <rootfs.tar.bz2> <out.img> [total_MiB]
# Needs: sfdisk, mkfs.vfat (dosfstools), mtools, mke2fs (e2fsprogs >= 1.43 for -d). Run as root
# so ownership and device nodes in the rootfs are preserved. No loop devices needed.
set -euo pipefail
SRC=$1; TAR=$2; OUT=$3; TOTAL=${4:-1024}
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT

# Layout matches Gumstix mk2partsd: FAT32 boot at sector 128 (64 MiB), ext3 rootfs from sector 131072.
BOOT_START=128; BOOT_SECTORS=130944; ROOT_START=131072
TOTAL_SECTORS=$((TOTAL*2048)); ROOT_SECTORS=$((TOTAL_SECTORS-ROOT_START))

truncate -s ${TOTAL}M "$OUT"
sfdisk -q "$OUT" <<EOF
label: dos
${BOOT_START},${BOOT_SECTORS},c,*
${ROOT_START},${ROOT_SECTORS},83
EOF

# Boot partition. MLO is copied first so it is the first, contiguous file (OMAP3 ROM requirement).
truncate -s $((BOOT_SECTORS*512)) "$WORK/boot.vfat"
mkfs.vfat -F 32 -n boot -h $BOOT_START -g 255/63 "$WORK/boot.vfat" >/dev/null
for f in MLO u-boot.bin uImage; do mcopy -i "$WORK/boot.vfat" "$SRC/$f" ::$f; done
mdir -i "$WORK/boot.vfat" ::

# Root filesystem: ext3 with only features a 3.0 kernel and e2fsprogs 1.41 understand.
mkdir "$WORK/root"; tar -xjpf "$TAR" -C "$WORK/root" --numeric-owner
mke2fs -q -F -t ext3 -L rootfs -I 256 \
  -O none,has_journal,ext_attr,resize_inode,dir_index,filetype,sparse_super,large_file \
  -d "$WORK/root" "$WORK/root.ext3" $((ROOT_SECTORS/2))k

dd if="$WORK/boot.vfat" of="$OUT" bs=512 seek=$BOOT_START conv=notrunc status=none
dd if="$WORK/root.ext3" of="$OUT" bs=512 seek=$ROOT_START conv=notrunc status=none
sfdisk -l "$OUT"
