# Build environment for the Overo: cross toolchain plus SD-card image tools.
# Ubuntu 24.04 (GCC 13): U-Boot v2020.07 builds cleanly with it. Newer GCCs (14+) turn old
# warnings into errors that 2020-era code trips over.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential gcc-arm-linux-gnueabihf \
        bison flex bc libssl-dev device-tree-compiler swig python3 python3-dev \
        u-boot-tools git ca-certificates file kmod cpio lzop rsync \
        fdisk dosfstools mtools e2fsprogs \
    && rm -rf /var/lib/apt/lists/*

ENV CROSS_COMPILE=arm-linux-gnueabihf- ARCH=arm
WORKDIR /work
