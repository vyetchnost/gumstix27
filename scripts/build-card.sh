#!/bin/bash
# Build a bootable Debian SD card image for the Overo + Tobi: out/overo-<suite>.img
#
#   scripts/build-uboot.sh && scripts/build-linux.sh   # first, for the bootloader and kernel
#   scripts/build-card.sh
#
# Settings: configs/card.conf. Fixed files for the root filesystem: configs/rootfs-overlay/.
# The Debian base is downloaded once and cached in out/cache/ (rebuilt when the package list
# changes). Your SSH public key (SSH_PUBKEY_FILE, or the first of ~/.ssh/id_ed25519.pub,
# id_ecdsa.pub, id_rsa.pub) is installed for root. The WiFi config named by WIFI_CONF in
# card.conf (outside the repo: it holds the network key) is installed if it exists.
#
# Write the image to a card from the Mac (check the disk number first!):
#   diskutil list
#   diskutil unmountDisk /dev/diskN
#   sudo dd if=out/overo-trixie.img of=/dev/rdiskN bs=4m status=progress && diskutil eject /dev/diskN
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
IMAGE=gumstix27-rootfs

KEYFILE=${SSH_PUBKEY_FILE:-}
if [ -z "$KEYFILE" ]; then
  for k in ~/.ssh/id_ed25519.pub ~/.ssh/id_ecdsa.pub ~/.ssh/id_rsa.pub; do
    [ -f "$k" ] && { KEYFILE=$k; break; }
  done
fi
SSH_PUBKEY=""
if [ -n "$KEYFILE" ]; then
  SSH_PUBKEY=$(cat "$KEYFILE")
  echo "Installing SSH key for root: $KEYFILE"
else
  echo "No SSH public key found: root logs in on the serial console only."
fi

. "$REPO/configs/card.conf"
WIFI_MOUNT=()
if [ -n "${WIFI_CONF:-}" ] && [ -f "$WIFI_CONF" ]; then
  echo "Installing WiFi config: $WIFI_CONF"
  WIFI_MOUNT=(-v "$WIFI_CONF:/wifi.conf:ro")
else
  echo "No WiFi config (${WIFI_CONF:-WIFI_CONF not set}): the card is built without WiFi."
fi

docker build -q -t "$IMAGE" -f "$REPO/docker/rootfs.Dockerfile" "$REPO/docker" > /dev/null

# --privileged: mmdebstrap mounts /proc and /sys inside the new root filesystem.
docker run --rm -it --privileged -e SSH_PUBKEY="$SSH_PUBKEY" -v "$REPO:/work" ${WIFI_MOUNT[@]+"${WIFI_MOUNT[@]}"} "$IMAGE" \
  bash /work/scripts/card/build-in-container.sh
