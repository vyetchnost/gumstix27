# Cross-build environment for armhf programs on the board's Debian trixie: the SGX userspace
# (Mesa, kmscube; scripts/build-sgx.sh), Quake 3 (ioquake3, gl4es; scripts/build-q3.sh) and
# Descent 3 (scripts/build-d3.sh).
# Trixie itself, so the armhf libraries it links against are the ones on the card.
FROM debian:trixie

ENV DEBIAN_FRONTEND=noninteractive
RUN dpkg --add-architecture armhf && apt-get update && apt-get install -y --no-install-recommends \
        build-essential crossbuild-essential-armhf pkgconf git ca-certificates file \
        meson ninja-build cmake python3-mako python3-yaml python3-packaging bison flex \
        libdrm-dev:armhf libexpat1-dev:armhf zlib1g-dev:armhf libudev-dev:armhf \
        libsdl2-dev:armhf \
        libsdl3-dev:armhf libglm-dev libplog-dev libcpp-httplib-dev:armhf \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work
