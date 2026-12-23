#!/bin/bash
# Runs inside the gumstix27-sgx container (Debian trixie, started by scripts/build-q3.sh):
# cross-builds ioquake3 and gl4es for armhf and packages them with the launcher under
# /opt/ioquake3.
set -euo pipefail
. /work/configs/q3.version
. /work/scripts/sgx/fetch.sh

W=/work/out/build/q3
ST=/tmp/stage
rm -rf "$ST" /tmp/ioq3-build /tmp/gl4es-build

fetch_pinned "$W/ioq3" "$IOQ3_REPO" "$IOQ3_BRANCH" "$IOQ3_REV"
fetch_pinned "$W/gl4es" "$GL4ES_REPO" "$GL4ES_BRANCH" "$GL4ES_REV"
for p in /work/patches/ioq3/*.patch; do
  echo "Applying $(basename "$p")"
  git -C "$W/ioq3" apply "$p"
done

cat > /tmp/armhf.cmake <<'TC'
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR armv7l)
set(CMAKE_C_COMPILER arm-linux-gnueabihf-gcc)
set(CMAKE_CXX_COMPILER arm-linux-gnueabihf-g++)
set(CMAKE_C_FLAGS_INIT "-march=armv7-a -mfpu=neon -mfloat-abi=hard")
set(CMAKE_LIBRARY_ARCHITECTURE arm-linux-gnueabihf)
set(ENV{PKG_CONFIG_LIBDIR} /usr/lib/arm-linux-gnueabihf/pkgconfig:/usr/share/pkgconfig)
TC

echo "== gl4es"
# NOX11: no GLX; SDL creates the (OpenGL ES 2.0) context, gl4es only provides the OpenGL calls.
cmake -S "$W/gl4es" -B /tmp/gl4es-build -DCMAKE_TOOLCHAIN_FILE=/tmp/armhf.cmake \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo -DNOX11=ON
cmake --build /tmp/gl4es-build -j"$(nproc)"

echo "== ioquake3"
# The bundled libraries apart from SDL, which comes from Debian (for its KMS/DRM video driver).
# No dedicated server, VoIP, Mumble, Opus or HTTP downloads; game logic from the QVMs in pak8.
cmake -S "$W/ioq3" -B /tmp/ioq3-build -DCMAKE_TOOLCHAIN_FILE=/tmp/armhf.cmake \
  -DCMAKE_BUILD_TYPE=Release -DUSE_INTERNAL_LIBS=ON -DUSE_INTERNAL_SDL=OFF \
  -DBUILD_SERVER=OFF -DBUILD_GAME_LIBRARIES=OFF -DUSE_MUMBLE=OFF -DUSE_VOIP=OFF \
  -DUSE_CODEC_OPUS=OFF -DUSE_HTTP=OFF
cmake --build /tmp/ioq3-build -j"$(nproc)"

D=$ST/opt/ioquake3
install -d "$D/gl4es"
install -m 0755 /tmp/ioq3-build/Release/ioquake3 "$D/"
install -m 0644 /tmp/ioq3-build/Release/renderer_opengl1.so /tmp/ioq3-build/Release/renderer_opengl2.so "$D/"
# gl4es writes its library into its source tree (lib/), not the build directory.
install -m 0644 "$W/gl4es/lib/libGL.so.1" "$D/gl4es/"
arm-linux-gnueabihf-strip "$D/ioquake3" "$D"/*.so "$D/gl4es/libGL.so.1"
install -m 0755 /work/configs/q3/q3 "$D/q3"
install -m 0644 /work/configs/q3/alsoft.conf "$D/alsoft.conf"
mkdir -p /work/out/q3
tar -C "$ST" --owner=0 --group=0 -czf /work/out/q3/ioquake3-armhf.tar.gz .
