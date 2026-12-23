#!/bin/bash
# Build Quake 3 for the Overo: ioquake3 with the original (opengl1) renderer, on the SGX530
# through gl4es (configs/q3.version, patches/ioq3/). Needs the GPU stack on the card
# (scripts/build-sgx.sh, SGX=yes).
#
#   scripts/build-q3.sh       # out/q3/ioquake3-armhf.tar.gz: /opt/ioquake3 on the card (Q3=yes)
#
# The game data is not included: copy pak0.pk3 (the CD) and pak1-pak8.pk3 (the 1.32 point
# release) to /root/.q3a/baseq3/ on the board, then run /opt/ioquake3/q3.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)

docker build -q -t gumstix27-sgx -f "$REPO/docker/sgx.Dockerfile" "$REPO/docker" > /dev/null
rm -rf "$REPO/out/q3"
docker run --rm -it -v "$REPO:/work" gumstix27-sgx bash /work/scripts/q3/build-in-container.sh
ls -l "$REPO/out/q3"
