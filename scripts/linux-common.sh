# Shared by get-linux.sh and build-linux.sh (sourced, not run).
#
# The kernel source, its build tree and installed modules live outside the repo, on a
# case-sensitive volume: the kernel has files and modules whose names differ only in case
# (xt_DSCP.c / xt_dscp.c, xt_DSCP.ko / xt_dscp.ko), which a default macOS volume cannot hold.
#
#   LINUX_WORK (default /Volumes/gumstix-linux)
#     linux/   source, a shallow clone of the tag in configs/linux.version
#     build/   out-of-tree build (O=)
#     modules/ modules_install staging

REPO=$(cd "$(dirname "$0")/.." && pwd)
LINUX_WORK=${LINUX_WORK:-/Volumes/gumstix-linux}
# shellcheck source=../configs/linux.version
. "$REPO/configs/linux.version"

require_case_sensitive() {
  [ -d "$LINUX_WORK" ] || { echo "$LINUX_WORK does not exist. Create a case-sensitive APFS volume, e.g.:
  diskutil list        # find the APFS container of your main disk (e.g. disk3)
  diskutil apfs addVolume disk3 \"Case-sensitive APFS\" gumstix-linux
or set LINUX_WORK to a directory on a case-sensitive filesystem." >&2; exit 1; }
  local lower="$LINUX_WORK/.case-test-$$" upper="$LINUX_WORK/.CASE-TEST-$$"
  touch "$lower"
  if [ -e "$upper" ]; then
    rm -f "$lower"
    echo "$LINUX_WORK is on a case-insensitive filesystem; the kernel needs a case-sensitive one." >&2
    exit 1
  fi
  rm -f "$lower"
}
