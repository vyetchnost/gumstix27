# Cross-build environment for the SGX userspace (Mesa, kmscube) for the board's Debian trixie
# armhf: trixie itself, so the armhf libraries it links against are the ones on the card.
FROM debian:trixie

ENV DEBIAN_FRONTEND=noninteractive
RUN dpkg --add-architecture armhf && apt-get update && apt-get install -y --no-install-recommends \
        build-essential crossbuild-essential-armhf pkgconf git ca-certificates file \
        meson ninja-build python3-mako python3-yaml python3-packaging bison flex \
        libdrm-dev:armhf libexpat1-dev:armhf zlib1g-dev:armhf libudev-dev:armhf \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work
