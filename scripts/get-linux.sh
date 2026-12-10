#!/bin/bash
# Fetch the pinned kernel source (configs/linux.version) onto the case-sensitive volume.
#
#   scripts/get-linux.sh       # shallow clone of LINUX_TAG into $LINUX_WORK/linux
#
# Re-run after changing LINUX_TAG: it fetches the new tag and checks it out.
set -euo pipefail
. "$(dirname "$0")/linux-common.sh"
require_case_sensitive

SRC="$LINUX_WORK/linux"
if [ -d "$SRC/.git" ]; then
  git -C "$SRC" fetch --depth 1 origin tag "$LINUX_TAG"
  git -C "$SRC" checkout -q "$LINUX_TAG"
else
  git clone --depth 1 --branch "$LINUX_TAG" "$LINUX_REPO" "$SRC"
fi
echo "Kernel source: $SRC at $(git -C "$SRC" describe --tags)"
