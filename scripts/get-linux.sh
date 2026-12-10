#!/bin/bash
# Fetch the pinned kernel source (configs/linux.version) onto the case-sensitive volume and
# apply our patches (patches/linux/*.patch, in name order).
#
#   scripts/get-linux.sh       # shallow clone of LINUX_TAG into $LINUX_WORK/linux, then patch
#
# Re-run after changing LINUX_TAG or adding a patch. It resets the source to the clean tag
# first, so any edits made directly in $LINUX_WORK/linux are discarded: keep changes as
# patches in the repo. The build tree ($LINUX_WORK/build) is kept, so rebuilds stay quick.
set -euo pipefail
. "$(dirname "$0")/linux-common.sh"
require_case_sensitive

SRC="$LINUX_WORK/linux"
if [ -d "$SRC/.git" ]; then
  git -C "$SRC" fetch -q --depth 1 origin tag "$LINUX_TAG"
  git -C "$SRC" checkout -q -f "$LINUX_TAG"
  git -C "$SRC" clean -q -fd
else
  git clone --depth 1 --branch "$LINUX_TAG" "$LINUX_REPO" "$SRC"
fi

for p in "$REPO"/patches/linux/*.patch; do
  [ -e "$p" ] || continue
  echo "Applying $(basename "$p")"
  git -C "$SRC" apply "$p"
done
echo "Kernel source: $SRC at $(git -C "$SRC" describe --tags), $(ls "$REPO"/patches/linux/*.patch 2>/dev/null | wc -l | tr -d ' ') patch(es)"
