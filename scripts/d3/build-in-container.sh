#!/bin/bash
# Runs inside the gumstix27-sgx container (Debian trixie, started by scripts/build-d3.sh):
# cross-builds Descent 3 for armhf and packages it with the launcher under /opt/descent3.
set -euo pipefail
. /work/configs/d3.version
. /work/scripts/sgx/fetch.sh

SRC=/work/out/build/d3
ST=/tmp/stage
rm -rf "$ST" /tmp/d3-build /tmp/d3-tools

fetch_pinned "$SRC" "$D3_REPO" "$D3_BRANCH" "$D3_REV"
for p in /work/patches/d3/*.patch; do
  echo "Applying $(basename "$p")"
  git -C "$SRC" apply "$p"
done

# HogMaker packs the level scripts and has to run here, not on the board. The game's own way is
# a second, native configuration of everything; this is all it comes to.
mkdir -p /tmp/d3-tools
c++ -std=c++17 -O2 -I"$SRC/lib" "$SRC"/tools/HogMaker/*.cpp -o /tmp/d3-tools/HogMaker
cat > /tmp/d3-tools/HogMakerConfig.cmake <<'CM'
add_executable(HogMaker IMPORTED)
set_target_properties(HogMaker PROPERTIES IMPORTED_LOCATION /tmp/d3-tools/HogMaker)
CM

# DownloadProgress: what newer versions of cpp-httplib than trixie's call Progress.
cat > /tmp/armhf.cmake <<'TC'
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR armv7l)
set(CMAKE_C_COMPILER arm-linux-gnueabihf-gcc)
set(CMAKE_CXX_COMPILER arm-linux-gnueabihf-g++)
set(CMAKE_C_FLAGS_INIT "-mcpu=cortex-a8 -mfpu=neon -mfloat-abi=hard")
set(CMAKE_CXX_FLAGS_INIT "-mcpu=cortex-a8 -mfpu=neon -mfloat-abi=hard -DDownloadProgress=Progress")
set(CMAKE_LIBRARY_ARCHITECTURE arm-linux-gnueabihf)
set(ENV{PKG_CONFIG_LIBDIR} /usr/lib/arm-linux-gnueabihf/pkgconfig:/usr/share/pkgconfig)
TC

cmake -S "$SRC" -B /tmp/d3-build -G Ninja -DCMAKE_TOOLCHAIN_FILE=/tmp/armhf.cmake \
  -DCMAKE_BUILD_TYPE=Release -DENABLE_LOGGER=ON -DHogMaker_DIR=/tmp/d3-tools
ninja -C /tmp/d3-build

D=$ST/opt/descent3
install -d "$D"
install -m 0755 /tmp/d3-build/build/Descent3 "$D/"
arm-linux-gnueabihf-strip "$D/Descent3"
# The level scripts, built for this machine. The game searches its own directory first, so a
# d3-linux.hog from the CD (x86) next to the game data does no harm.
install -m 0644 /tmp/d3-build/build/d3-linux.hog "$D/"
cp -r /tmp/d3-build/build/netgames /tmp/d3-build/build/online "$D/"
install -m 0755 /work/configs/d3/d3 "$D/d3"
install -m 0644 /work/configs/d3/alsoft.conf "$D/alsoft.conf"
mkdir -p /work/out/d3
tar -C "$ST" --owner=0 --group=0 -czf /work/out/d3/descent3-armhf.tar.gz .
