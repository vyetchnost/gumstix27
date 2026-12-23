#!/bin/bash
# Runs inside the gumstix27-build container (started by scripts/build-sgx.sh), the image the
# kernel is built in: builds TI's SGX kernel module, pvrsrvkm.ko, against the kernel build
# tree in /kwork/build, so its symbol versions match the kernel on the card.
set -euo pipefail
. /work/configs/sgx.version
. /work/scripts/sgx/fetch.sh

B=/kwork/build
SRC=/work/out/build/sgx/km
grep -qx 'CONFIG_PREEMPT_VOLUNTARY=y' $B/.config || {
  echo "The kernel in $B is not preemptible; TI's driver needs CONFIG_PREEMPT_VOLUNTARY=y.
configs/linux-overo.config has it: remove $B/.config and run scripts/build-linux.sh." >&2
  exit 1
}
[ -f $B/Module.symvers ] || { echo "No $B/Module.symvers: run scripts/build-linux.sh first" >&2; exit 1; }

fetch_pinned "$SRC" "$SGX_KM_REPO" "$SGX_KM_BRANCH" "$SGX_KM_REV"
for p in /work/patches/sgx/*.patch; do
  echo "Applying $(basename "$p")"
  git -C "$SRC" apply "$p"
done

# ti343x_linux: SGX530 rev 121, the OMAP34xx/35xx. lws-generic: no window system of TI's own
# (Mesa provides EGL and GBM).
make -C "$SRC" -j"$(nproc)" \
  KERNELDIR=$B ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- KERNEL_CROSS_COMPILE=arm-linux-gnueabihf- \
  PVR_BUILD_DIR=ti343x_linux WINDOW_SYSTEM=lws-generic BUILD=release
mkdir -p /work/out/sgx
cp "$SRC/eurasiacon/binary_ti343x_linux_lws-generic_release/target_armhf/pvrsrvkm.ko" /work/out/sgx/
arm-linux-gnueabihf-strip --strip-debug /work/out/sgx/pvrsrvkm.ko
