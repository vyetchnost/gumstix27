#!/bin/bash
# Runs inside the gumstix27-sgx container (Debian trixie, started by scripts/build-sgx.sh):
# packages TI's closed SGX userspace and cross-builds TI's Mesa and kmscube for armhf.
# Everything goes under /usr/local on the board, apart from Debian's own files.
set -euo pipefail
. /work/configs/sgx.version
. /work/scripts/sgx/fetch.sh

W=/work/out/build/sgx
ST=/tmp/stage
rm -rf "$ST"

fetch_pinned "$W/um" "$SGX_UM_REPO" "$SGX_UM_BRANCH" "$SGX_UM_REV"
fetch_pinned "$W/mesa" "$MESA_REPO" "$MESA_BRANCH" "$MESA_REV"
fetch_pinned "$W/kmscube" "$KMSCUBE_REPO" "$KMSCUBE_BRANCH" "$KMSCUBE_REV"

echo "== TI userspace (ti343x_linux)"
make -s -C "$W/um" install DESTDIR="$ST" TARGET_PRODUCT=ti343x_linux \
  bindir=/usr/local/bin libdir=/usr/local/lib sysconfdir=/usr/local/etc
rm -rf "$ST/usr/local/etc"      # its SysV init script; the card uses overo-sgx.service

cat > /tmp/armhf.cross <<'CROSS'
[binaries]
c = 'arm-linux-gnueabihf-gcc'
cpp = 'arm-linux-gnueabihf-g++'
ar = 'arm-linux-gnueabihf-ar'
strip = 'arm-linux-gnueabihf-strip'
pkg-config = 'pkgconf'

[properties]
pkg_config_libdir = '/usr/local/lib/pkgconfig:/usr/lib/arm-linux-gnueabihf/pkgconfig:/usr/share/pkgconfig'

[built-in options]
c_args = ['-march=armv7-a', '-mfpu=neon', '-mfloat-abi=hard']
cpp_args = ['-march=armv7-a', '-mfpu=neon', '-mfloat-abi=hard']

[host_machine]
system = 'linux'
cpu_family = 'arm'
cpu = 'cortex-a8'
endian = 'little'
CROSS

echo "== Mesa (sgx Gallium driver)"
# Only the SGX driver, for DRM/KMS + GBM (no X11 or Wayland), GLES only (the SGX530 has no
# desktop GL). Mesa installs it as omapdrm_dri.so (and pvr, tilcdc, tidss) too: EGL picks the
# driver by the name of the display's DRM driver, and the display here is omapdrm.
meson setup /tmp/mesa-build "$W/mesa" --cross-file /tmp/armhf.cross \
  --prefix=/usr/local --libdir=lib --buildtype=release \
  -Dplatforms= -Dgallium-drivers=sgx -Dvulkan-drivers= -Dglx=disabled \
  -Degl=enabled -Dgbm=enabled -Dgles1=enabled -Dgles2=enabled -Dopengl=false \
  -Dshared-glapi=enabled -Dllvm=disabled -Dzstd=disabled -Dvalgrind=disabled \
  -Dlibunwind=disabled -Dlmsensors=disabled -Dexpat=enabled
ninja -C /tmp/mesa-build
DESTDIR="$ST" ninja -C /tmp/mesa-build install > /dev/null
ninja -C /tmp/mesa-build install > /dev/null    # into this container, for kmscube to build against

echo "== kmscube"
meson setup /tmp/kmscube-build "$W/kmscube" --cross-file /tmp/armhf.cross \
  --prefix=/usr/local --buildtype=release -Dgstreamer=disabled
ninja -C /tmp/kmscube-build kmscube
install -D -m 0755 /tmp/kmscube-build/kmscube "$ST/usr/local/bin/kmscube"
arm-linux-gnueabihf-strip "$ST/usr/local/bin/kmscube"

# Headers and pkg-config files are only for building against it.
rm -rf "$ST/usr/local/include" "$ST/usr/local/lib/pkgconfig"
mkdir -p /work/out/sgx
tar -C "$ST" --owner=0 --group=0 -czf /work/out/sgx/sgx-userspace.tar.gz .
