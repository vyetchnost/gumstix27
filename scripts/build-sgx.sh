#!/bin/bash
# Build the PowerVR SGX530 GPU stack for the Overo (OpenGL ES 2.0 on the HDMI display):
#
#   scripts/build-linux.sh      # first: the module is built against that kernel tree
#   scripts/build-sgx.sh
#
# Versions: configs/sgx.version (TI's kernel driver and closed userspace, TI's Mesa, kmscube).
# Sources are fetched into out/build/sgx/ and reset to the pinned commits on every run.
#
# Results in out/sgx/, installed by scripts/build-card.sh when SGX=yes in configs/card.conf:
#   pvrsrvkm.ko           the kernel module (lib/modules/<release>/extra/ on the card)
#   sgx-userspace.tar.gz  usr/local/: TI's libraries and pvrsrvctl, Mesa (libEGL, libgbm,
#                         libGLESv1_CM, libGLESv2, dri/omapdrm_dri.so), kmscube
set -euo pipefail
. "$(dirname "$0")/linux-common.sh"
require_case_sensitive

[ -f "$LINUX_WORK/build/Module.symvers" ] || { echo "No kernel build in $LINUX_WORK/build: run scripts/build-linux.sh first" >&2; exit 1; }

docker build -q -t gumstix27-build "$REPO/docker" > /dev/null
docker build -q -t gumstix27-sgx -f "$REPO/docker/sgx.Dockerfile" "$REPO/docker" > /dev/null

rm -rf "$REPO/out/sgx"
echo "== Kernel module"
docker run --rm -it -v "$REPO:/work" -v "$LINUX_WORK:/kwork" gumstix27-build bash /work/scripts/sgx/build-km.sh
echo "== Userspace"
docker run --rm -it -v "$REPO:/work" gumstix27-sgx bash /work/scripts/sgx/build-userspace.sh

echo "SGX stack for kernel $(cat "$REPO/out/linux/release" 2>/dev/null || echo '?')"
ls -l "$REPO/out/sgx"
