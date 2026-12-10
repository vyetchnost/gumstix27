# Debian root filesystem and SD card image builder for the Overo.
# Based on trixie itself, so mmdebstrap and the archive keyring match the release we build.
# Running armhf maintainer scripts needs binfmt emulation for 32-bit ARM in the Docker VM
# (Docker Desktop provides it; scripts/build-card.sh checks and says how to add it if missing).
FROM debian:trixie

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        mmdebstrap arch-test debian-archive-keyring ca-certificates gpg \
        fdisk dosfstools mtools e2fsprogs kmod \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
