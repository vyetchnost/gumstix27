#!/bin/bash
# Build Descent 3 for the Overo: the open source engine with an OpenGL ES 2.0 renderer for the
# SGX530 (configs/d3.version, patches/d3/). Needs the GPU stack on the card
# (scripts/build-sgx.sh, SGX=yes).
#
#   scripts/build-d3.sh       # out/d3/descent3-armhf.tar.gz: /opt/descent3 on the card
#
# The game data is not included: copy d3.hog, the other .hog files, missions/ and movies/ to
# /root/descent3/ on the board, then run /opt/descent3/d3.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)

docker build -q -t gumstix27-sgx -f "$REPO/docker/sgx.Dockerfile" "$REPO/docker" > /dev/null
rm -rf "$REPO/out/d3"
docker run --rm -it -v "$REPO:/work" gumstix27-sgx bash /work/scripts/d3/build-in-container.sh
ls -l "$REPO/out/d3"
