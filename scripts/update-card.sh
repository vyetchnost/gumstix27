#!/bin/bash
# Update a running card over SSH with what the builds made in out/, instead of writing a new
# image: the kernel (zImage, device trees, modules) and, if out/sgx/ exists, the SGX GPU stack
# (module, userspace under /usr/local, overo-sgx.service, the libraries it needs, cma=96M).
#
#   scripts/update-card.sh [root@192.168.0.33]
#   ssh root@192.168.0.33 reboot
#
# The files it replaces on the boot partition are kept as *.prev (zImage.prev, ...), so a card
# that doesn't boot can be put back from the Mac by renaming them. Debian packages come from
# the board's own network connection (apt-get). U-Boot and the rest of the root filesystem are
# left alone: for those, build a new image with scripts/build-card.sh.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
BOARD=${1:-root@192.168.0.33}
L=$REPO/out/linux
X=$REPO/out/sgx
RELEASE=$(cat "$L/release")
for f in "$L/boot/zImage" "$L/modules.tar.gz"; do
  [ -f "$f" ] || { echo "Missing $f: run scripts/build-linux.sh" >&2; exit 1; }
done
SGX=no
if [ -f "$X/pvrsrvkm.ko" ] && [ -f "$X/sgx-userspace.tar.gz" ]; then SGX=yes; fi
Q3=no
if [ $SGX = yes ] && [ -f "$REPO/out/q3/ioquake3-armhf.tar.gz" ]; then Q3=yes; fi
D3=no
if [ $SGX = yes ] && [ -f "$REPO/out/d3/descent3-armhf.tar.gz" ]; then D3=yes; fi

T=/tmp/update-card
echo "== Copying to $BOARD:$T (kernel $RELEASE, SGX: $SGX, Quake 3: $Q3, Descent 3: $D3)"
ssh "$BOARD" "rm -rf $T && mkdir -p $T/boot"
scp -q "$L/boot/zImage" "$L"/boot/*.dtb "$BOARD:$T/boot/"
scp -q "$L/modules.tar.gz" "$L/config" "$BOARD:$T/"
if [ $SGX = yes ]; then
  scp -q "$X/pvrsrvkm.ko" "$X/sgx-userspace.tar.gz" \
    "$REPO/configs/rootfs-overlay/etc/systemd/system/overo-sgx.service" \
    "$REPO/configs/rootfs-overlay/etc/ld.so.conf.d/00-usr-local.conf" "$BOARD:$T/"
fi
[ $Q3 = yes ] && scp -q "$REPO/out/q3/ioquake3-armhf.tar.gz" "$BOARD:$T/"
if [ $D3 = yes ]; then
  scp -q "$REPO/out/d3/descent3-armhf.tar.gz" \
    "$REPO/configs/rootfs-overlay/usr/local/sbin/overo-grow-root" "$BOARD:$T/"
fi

ssh "$BOARD" RELEASE="$RELEASE" SGX=$SGX Q3=$Q3 D3=$D3 T=$T sh -s <<'REMOTE'
set -eu
F=/boot/firmware
echo "== Boot partition ($F)"
for f in $T/boot/*; do
  n=$(basename "$f")
  [ -f "$F/$n" ] && cp "$F/$n" "$F/$n.prev"
  cp "$f" "$F/$n"
  echo "   $n"
done
echo "== Modules for $RELEASE"
tar -xzf $T/modules.tar.gz -C /usr
cp $T/config /boot/config-$RELEASE
if [ "$SGX" = yes ]; then
  echo "== SGX"
  install -D -m 0644 $T/pvrsrvkm.ko /usr/lib/modules/$RELEASE/extra/pvrsrvkm.ko
  tar -xzf $T/sgx-userspace.tar.gz -C / --no-overwrite-dir
  install -m 0644 $T/00-usr-local.conf /etc/ld.so.conf.d/00-usr-local.conf
  ldconfig
  install -m 0644 $T/overo-sgx.service /etc/systemd/system/overo-sgx.service
  systemctl daemon-reload
  systemctl enable overo-sgx.service
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q libdrm2 libexpat1 libstdc++6 > /dev/null
  if ! grep -q '^optargs=.*cma=' $F/uEnv.txt; then
    cp $F/uEnv.txt $F/uEnv.txt.prev
    sed -i 's/^optargs=\(.*\)$/optargs=\1 cma=96M/; s/^optargs= cma=96M$/optargs=cma=96M/' $F/uEnv.txt
    echo "   uEnv.txt: $(grep '^optargs=' $F/uEnv.txt)"
  fi
fi
if [ "$Q3" = yes ]; then
  echo "== Quake 3 (/opt/ioquake3)"
  tar -xzf $T/ioquake3-armhf.tar.gz -C / --no-overwrite-dir
  mkdir -p /root/.q3a/baseq3
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q libsdl2-2.0-0 libopenal1 > /dev/null
  ldconfig
fi
if [ "$D3" = yes ]; then
  echo "== Descent 3 (/opt/descent3)"
  tar -xzf $T/descent3-armhf.tar.gz -C / --no-overwrite-dir
  mkdir -p /root/descent3
  install -m 0755 $T/overo-grow-root /usr/local/sbin/overo-grow-root
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q libsdl3-0 libcpp-httplib0.18 libopenal1 fdisk > /dev/null
  ldconfig
fi
depmod -a "$RELEASE"
sync
rm -rf $T
echo "== Done: reboot to start kernel $RELEASE"
REMOTE
