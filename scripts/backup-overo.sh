#!/bin/bash
# Back up a Gumstix Overo before we change anything on it.
# Run on the Mac (or the Pi) while the board is booted from the stock 2011 SD card:
#
#   scripts/backup-overo.sh [board-address]      # default 192.168.2.3
#
# Saves into backups/overo-<date>/ (git-ignored):
#   info/            board identity: CPU and die ID, MAC and Bluetooth addresses, MTD layout,
#                    dmesg, kernel command line, installed packages
#   mtdN-<name>.bin  every NAND partition, read through ECC (x-loader, u-boot, env, kernel, rootfs)
#   nand-rootfs.tar.gz  the 2010 JFFS2 root filesystem as files, mounted read-only
#   SHA256SUMS
# Nothing on the board is written. You type the root password once (one shared ssh connection).
set -euo pipefail

HOST=${1:-192.168.2.3}
REPO=$(cd "$(dirname "$0")/.." && pwd)
OUT="$REPO/backups/overo-$(date +%Y%m%d-%H%M)"
CTL="${TMPDIR:-/tmp}/overo-ssh-$$"

# The board's 2011 OpenSSH only offers ssh-rsa host keys and SHA-1 key exchange.
SSH=(ssh -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa
     -o KexAlgorithms=+diffie-hellman-group14-sha1
     -o ControlMaster=auto -o ControlPath="$CTL" -o ControlPersist=15m
     "root@$HOST")
# </dev/null: ssh must not read our stdin, or it eats the partition list the loop is reading.
on_board() { "${SSH[@]}" "$@" < /dev/null; }
cleanup() { ssh -o ControlPath="$CTL" -O exit "root@$HOST" 2>/dev/null || true; }
trap cleanup EXIT

mkdir -p "$OUT/info"
echo "Backing up root@$HOST into $OUT"
on_board true   # opens the shared connection; asks for the password here

echo "- board info"
info() { on_board "$2" > "$OUT/info/$1.txt" 2>&1 || true; }
info uname        'uname -a'
info cpuinfo      'cat /proc/cpuinfo'
info cmdline      'cat /proc/cmdline'
info mtd          'cat /proc/mtd'
info dmesg        'dmesg'
info ifconfig     'ifconfig -a'
info mac-addresses 'for i in /sys/class/net/*; do echo "$(basename $i) $(cat $i/address)"; done'
info bluetooth    'hciconfig -a'
info packages     'opkg list-installed'
info df           'df -h; mount'
# OMAP3 die ID registers (control module, always readable); U-Boot prints the same as "Die ID #".
info die-id       'for a in 0x4830A224 0x4830A220 0x4830A21C 0x4830A218; do devmem $a 2>/dev/null || echo "devmem missing"; done'

echo "- NAND partitions"
# /proc/mtd lines look like: mtd4: 1f980000 00020000 "rootfs"
ROOTFS_MTD=""
while read -r dev size _erase name <&3; do
  case "$dev" in mtd*:) ;; *) continue ;; esac
  n=${dev%:}; name=${name//\"/}
  file="$OUT/$n-${name// /-}.bin"
  printf '  %-6s %-20s %d bytes\n' "$n" "$name" $((16#$size))
  on_board "if command -v nanddump >/dev/null 2>&1; then nanddump --omitoob /dev/$n; else dd if=/dev/$n bs=128k; fi" \
    > "$file" 2>> "$OUT/info/nand-read-log.txt" || echo "    (read reported errors, see info/nand-read-log.txt)"
  got=$(wc -c < "$file" | tr -d ' ')
  [ "$got" -eq $((16#$size)) ] || echo "    WARNING: got $got bytes, expected $((16#$size))"
  [ "$name" = rootfs ] && ROOTFS_MTD=${n#mtd}
done 3< "$OUT/info/mtd.txt"

if [ -n "$ROOTFS_MTD" ]; then
  echo "- 2010 root filesystem as files (mounted read-only)"
  on_board "mkdir -p /tmp/nandroot && mount -t jffs2 -o ro /dev/mtdblock$ROOTFS_MTD /tmp/nandroot && tar cf - -C /tmp/nandroot .; r=\$?; umount /tmp/nandroot; exit \$r" \
    2>> "$OUT/info/nand-read-log.txt" | gzip > "$OUT/nand-rootfs.tar.gz" \
    || echo "    (tar reported errors, see info/nand-read-log.txt)"
fi

echo "- checksums"
(cd "$OUT" && find . -type f ! -name SHA256SUMS | sort | xargs shasum -a 256 > SHA256SUMS)
du -sh "$OUT"
echo "Done."
