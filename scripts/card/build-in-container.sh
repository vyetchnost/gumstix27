#!/bin/bash
# Runs inside the gumstix27-rootfs container (started by scripts/build-card.sh).
# Builds a Debian armhf root filesystem, installs our kernel, and assembles a bootable
# SD card image for the Overo + Tobi. Everything is staged on the container's own
# (Linux) filesystem; only the cache tarball and the final image land in /work/out.
set -euo pipefail

. /work/configs/card.conf
OUT=/work/out
L=$OUT/linux
U=$OUT/u-boot
IMG=$OUT/overo-$DEBIAN_SUITE.img
R=/tmp/rootfs
S=/tmp/stage

for f in "$L/boot/zImage" "$L/boot/omap3-overo-tobi.dtb" "$L/modules.tar.gz" "$L/release" \
         "$L/config" "$U/xloader/u-boot.bin" "$U/MLO" "$U/u-boot.img"; do
  [ -f "$f" ] || { echo "Missing $f: run scripts/build-uboot.sh and scripts/build-linux.sh first" >&2; exit 1; }
done
RELEASE=$(cat "$L/release")

# --- 1. Base root filesystem (cached; rebuilt when suite, mirror or package list change) ---
KEY=$(printf '%s\n' "$DEBIAN_SUITE" "$DEBIAN_MIRROR" "$DEBIAN_COMPONENTS" "${LOCALE:-}" $PACKAGES | sha256sum | cut -c1-12)
CACHE=$OUT/cache/rootfs-$DEBIAN_SUITE-armhf-$KEY.tar
if [ ! -f "$CACHE" ]; then
  # arch-test runs a tiny armhf program; emulation through binfmt (qemu) counts.
  if ! arch-test armhf > /tmp/arch-test.log 2>&1; then
    cat /tmp/arch-test.log >&2
    echo "This Docker VM cannot run 32-bit ARM (armhf) programs, which the Debian installer
needs. Register the emulator once, then run scripts/build-card.sh again:
  docker run --privileged --rm tonistiigi/binfmt --install arm" >&2
    exit 1
  fi
  echo "== Building the Debian $DEBIAN_SUITE armhf base (cached as $(basename "$CACHE"))"
  mkdir -p "$OUT/cache"
  mmdebstrap --mode=root --architectures=armhf --variant=minbase \
    --components="$DEBIAN_COMPONENTS" \
    --include="$(echo $PACKAGES | tr ' ' ',')" \
    --customize-hook='chroot "$1" systemctl enable systemd-networkd' \
    --customize-hook="if [ -n '${LOCALE:-}' ]; then sed -i 's/^# *${LOCALE:-x} /${LOCALE:-x} /' \"\$1/etc/locale.gen\" && chroot \"\$1\" locale-gen && echo 'LANG=${LOCALE:-}' > \"\$1/etc/default/locale\"; fi" \
    --format=tar \
    "$DEBIAN_SUITE" "$CACHE.part" "$DEBIAN_MIRROR"
  mv "$CACHE.part" "$CACHE"
fi

echo "== Unpacking the base"
rm -rf "$R" "$S"
mkdir -p "$R" "$S"
tar -xpf "$CACHE" -C "$R" --numeric-owner

# --- 2. Our settings ---
echo "== Configuring ($HOSTNAME, kernel $RELEASE)"
echo "$HOSTNAME" > "$R/etc/hostname"
cat > "$R/etc/hosts" <<EOF
127.0.0.1	localhost
127.0.1.1	$HOSTNAME
::1		localhost ip6-localhost ip6-loopback
EOF

mkdir -p "$R/boot/firmware"
cat > "$R/etc/fstab" <<EOF
/dev/mmcblk0p2	/		ext4	defaults,noatime	0 1
/dev/mmcblk0p1	/boot/firmware	vfat	defaults,noatime,nofail	0 2
EOF

mkdir -p "$R/etc/systemd/network"
{
  echo "[Match]"
  echo "Driver=smsc911x"
  echo
  echo "[Network]"
  echo "Address=$ETH_ADDRESS"
  [ -n "$ETH_GATEWAY" ] && echo "Gateway=$ETH_GATEWAY"
  [ -n "$ETH_DNS" ] && echo "DNS=$ETH_DNS"
  echo "DHCP=ipv4"
} > "$R/etc/systemd/network/10-tobi-ethernet.network"

# Files that are the same on every card (serial autologin and the like). Copy file by file
# as root:root 0644 (0755 if executable): the overlay comes from the Mac with its owner and
# modes, and copying directories over the root filesystem would stamp those onto / and /etc.
OV=/work/configs/rootfs-overlay
(cd "$OV" && find . -type f) | while read -r f; do
  mode=0644; [ -x "$OV/$f" ] && mode=0755
  install -D -o root -g root -m $mode "$OV/$f" "$R/${f#./}"
done
# Enable our services (what "systemctl enable" would link).
mkdir -p "$R/etc/systemd/system/multi-user.target.wants"
ln -sf /etc/systemd/system/overo-bluetooth.service "$R/etc/systemd/system/multi-user.target.wants/"
# USB network gadget on the OTG port, only in peripheral mode. Otherwise drop its network,
# DNS and forwarding files, so a host-mode card doesn't route between interfaces.
if [ "${USB_OTG_MODE:-otg}" = peripheral ]; then
  ln -sf /etc/systemd/system/overo-usb-gadget.service "$R/etc/systemd/system/multi-user.target.wants/"
else
  rm -f "$R/etc/systemd/network/30-usb0.network" \
        "$R/etc/systemd/resolved.conf.d/50-usb0.conf" \
        "$R/etc/systemd/networkd.conf.d/50-forwarding.conf"
fi
# Headless Bluetooth speaker pairing: the PIN agent and the pairing window after boot, both
# started when the adapter appears (bluetooth.target).
mkdir -p "$R/etc/systemd/system/bluetooth.target.wants"
ln -sf /etc/systemd/system/overo-bt-agent.service "$R/etc/systemd/system/bluetooth.target.wants/"
ln -sf /etc/systemd/system/overo-bt-pairing.service "$R/etc/systemd/system/bluetooth.target.wants/"
install -d -m 0755 "$R/etc/bluetooth"
printf '# Written by the card build from BT_PIN in configs/card.conf.\n# <device address, alias or *> <PIN>\n* %s\n' "${BT_PIN:-0000}" > "$R/etc/bluetooth/overo-pins"
chmod 0600 "$R/etc/bluetooth/overo-pins"
printf '# Written by the card build from configs/card.conf.\nPAIRING_WINDOW=%s\n' "${BT_PAIRING_WINDOW:-180}" > "$R/etc/default/overo-bluetooth"
if [ -n "${SSH_PUBKEY:-}" ]; then
  install -d -m 700 "$R/root/.ssh"
  printf '%s\n' "$SSH_PUBKEY" > "$R/root/.ssh/authorized_keys"
  chmod 600 "$R/root/.ssh/authorized_keys"
fi

# WiFi regulatory database. wireless-regdb ships two signed copies; Debian's default is
# signed with Debian's key, which only Debian's own kernels trust. Ours, built from upstream,
# trusts the upstream maintainer's signature, so point regulatory.db at that copy.
chroot "$R" update-alternatives --set regulatory.db /lib/firmware/regulatory.db-upstream
# The country whose rules apply until an access point says otherwise.
if [ -n "${WIFI_COUNTRY:-}" ]; then
  echo "options cfg80211 ieee80211_regdom=$WIFI_COUNTRY" > "$R/etc/modprobe.d/cfg80211.conf"
fi

# Bluetooth: announce the board as an audio device (Class of Device 0x200414: Audio/Video,
# Loudspeaker, Audio service), so phones and Macs list it as a speaker; BlueZ's default leaves
# major class 0 (uncategorized), which phones hide. bluealsa-aplay plays what they stream to
# the audio out.
sed -i -E 's/^#?[[:space:]]*Class[[:space:]]*=.*/Class = 0x200414/' "$R/etc/bluetooth/main.conf"
grep -q '^Class = 0x200414' "$R/etc/bluetooth/main.conf" || { echo "main.conf: Class not set" >&2; exit 1; }

# WiFi: wlan0 by DHCP; the network itself only if build-card.sh passed in a wpa_supplicant
# config (it lives outside the repo).
printf '[Match]\nName=wlan0\n\n[Network]\nDHCP=yes\n' > "$R/etc/systemd/network/30-wlan0.network"
if [ -f /wifi.conf ]; then
  install -D -o root -g root -m 0600 /wifi.conf "$R/etc/wpa_supplicant/wpa_supplicant-wlan0.conf"
  # What "systemctl enable wpa_supplicant@wlan0" would link.
  ln -sf /usr/lib/systemd/system/wpa_supplicant@.service \
    "$R/etc/systemd/system/multi-user.target.wants/wpa_supplicant@wlan0.service"
  echo "   WiFi: wpa_supplicant@wlan0 enabled"
fi

# Kernel modules: the tarball holds lib/modules/<release>; Debian's /lib is a link to usr/lib.
tar -xzf "$L/modules.tar.gz" -C "$R/usr"
# The PowerVR SGX GPU (scripts/build-sgx.sh): TI's kernel module, its closed userspace and
# Mesa under /usr/local, and overo-sgx.service, which loads the module and starts the GPU.
if [ "${SGX:-no}" = yes ]; then
  for f in "$OUT/sgx/pvrsrvkm.ko" "$OUT/sgx/sgx-userspace.tar.gz"; do
    [ -f "$f" ] || { echo "Missing $f: run scripts/build-sgx.sh (or set SGX=no in configs/card.conf)" >&2; exit 1; }
  done
  KM_RELEASE=$(modinfo -F vermagic "$OUT/sgx/pvrsrvkm.ko" | cut -d' ' -f1)
  [ "$KM_RELEASE" = "$RELEASE" ] || { echo "out/sgx/pvrsrvkm.ko is for kernel $KM_RELEASE, not $RELEASE: run scripts/build-sgx.sh" >&2; exit 1; }
  install -D -o root -g root -m 0644 "$OUT/sgx/pvrsrvkm.ko" "$R/usr/lib/modules/$RELEASE/extra/pvrsrvkm.ko"
  tar -xzf "$OUT/sgx/sgx-userspace.tar.gz" -C "$R" --no-overwrite-dir
  chroot "$R" ldconfig
  ln -sf /etc/systemd/system/overo-sgx.service "$R/etc/systemd/system/multi-user.target.wants/"
  echo "   SGX: pvrsrvkm, userspace in /usr/local, overo-sgx.service enabled"
fi
# Quake 3 (scripts/build-q3.sh): /opt/ioquake3; the game data is copied to the card by hand.
if [ "${Q3:-no}" = yes ]; then
  [ "${SGX:-no}" = yes ] || { echo "Q3=yes needs SGX=yes (the game runs on the GPU)" >&2; exit 1; }
  [ -f "$OUT/q3/ioquake3-armhf.tar.gz" ] || { echo "Missing $OUT/q3/ioquake3-armhf.tar.gz: run scripts/build-q3.sh (or set Q3=no in configs/card.conf)" >&2; exit 1; }
  tar -xzf "$OUT/q3/ioquake3-armhf.tar.gz" -C "$R" --no-overwrite-dir
  install -d -m 0755 "$R/root/.q3a/baseq3"
  echo "   Quake 3: /opt/ioquake3 (game data goes in /root/.q3a/baseq3/)"
fi
# Descent 3 (scripts/build-d3.sh): /opt/descent3; the game data is copied to the card by hand.
if [ "${D3:-no}" = yes ]; then
  [ "${SGX:-no}" = yes ] || { echo "D3=yes needs SGX=yes (the game runs on the GPU)" >&2; exit 1; }
  [ -f "$OUT/d3/descent3-armhf.tar.gz" ] || { echo "Missing $OUT/d3/descent3-armhf.tar.gz: run scripts/build-d3.sh (or set D3=no in configs/card.conf)" >&2; exit 1; }
  tar -xzf "$OUT/d3/descent3-armhf.tar.gz" -C "$R" --no-overwrite-dir
  install -d -m 0755 "$R/root/descent3"
  echo "   Descent 3: /opt/descent3 (game data goes in /root/descent3/)"
fi
# /usr/local/lib first (configs/rootfs-overlay/etc/ld.so.conf.d/00-usr-local.conf).
chroot "$R" ldconfig
depmod -b "$R" "$RELEASE"
cp "$L/config" "$R/boot/config-$RELEASE"

# --- 3. Boot partition (FAT32): bootloaders, kernel, device trees, U-Boot settings ---
# The boot ROM tries the card before NAND, so it loads MLO (U-Boot's SPL), which loads
# u-boot.img; U-Boot imports uEnv.txt and runs uenvcmd, which boots the kernel from this
# partition. u-boot.bin (linked at 0x80008000) is a fallback for the 2011 X-Loader in NAND,
# if the board ever boots from NAND with this card in.
# Device-tree fix-ups that U-Boot applies after loading the .dtb (run fdtfixup, before bootz).
case "${USB_OTG_MODE:-otg}" in
  host) OTG_MODE_NUM=1 ;;
  peripheral) OTG_MODE_NUM=2 ;;
  otg) OTG_MODE_NUM= ;;
  *) echo "USB_OTG_MODE must be host, peripheral or otg (got '$USB_OTG_MODE')" >&2; exit 1 ;;
esac
FDTFIXUP=""
[ -n "$OTG_MODE_NUM" ] && FDTFIXUP="fdt set /ocp@68000000/target-module@480ab000/usb@0 mode <$OTG_MODE_NUM>"
RUNFIXUP=""
[ -n "$FDTFIXUP" ] && RUNFIXUP='fdt addr ${fdtaddr}; fdt resize 512; run fdtfixup; '

{
  echo "console=ttyS2,115200n8"
  echo "ethaddr=$ETHADDR"
  echo "fdtfile=omap3-overo-tobi.dtb"
  echo "optargs=${OPTARGS:-}"
  if [ -n "$FDTFIXUP" ]; then echo "fdtfixup=$FDTFIXUP"; fi
  echo 'uenvcmd=setenv bootargs console=${console} root=/dev/mmcblk0p2 rw rootfstype=ext4 rootwait ${optargs}; fatload mmc 0:1 ${loadaddr} zImage; fatload mmc 0:1 ${fdtaddr} ${fdtfile}; '"$RUNFIXUP"'bootz ${loadaddr} - ${fdtaddr}'
} > "$S/uEnv.txt"

BOOT_START=2048                                   # sectors: 1 MiB
BOOT_SECTORS=$((BOOT_SIZE_MIB * 2048))
ROOT_START=$((BOOT_START + BOOT_SECTORS))
ROOT_SECTORS=$((IMAGE_SIZE_MIB * 2048 - ROOT_START))

truncate -s $((BOOT_SECTORS * 512)) "$S/boot.vfat"
mkfs.vfat -F 32 -n BOOT -h $BOOT_START "$S/boot.vfat" > /dev/null
# MLO first, so it is the first and contiguous file (OMAP3 boot ROM requirement).
mcopy -i "$S/boot.vfat" "$U/MLO" "$U/u-boot.img" "$U/xloader/u-boot.bin" \
  "$L/boot/zImage" "$L"/boot/*.dtb "$S/uEnv.txt" ::

echo "== Root filesystem (ext4, $((ROOT_SECTORS / 2048)) MiB)"
mke2fs -q -F -t ext4 -L rootfs -d "$R" "$S/root.ext4" $((ROOT_SECTORS / 2))k

# --- 4. Card image ---
rm -f "$IMG"
truncate -s ${IMAGE_SIZE_MIB}M "$IMG"
sfdisk -q "$IMG" <<EOF
label: dos
$BOOT_START,$BOOT_SECTORS,c,*
$ROOT_START,$ROOT_SECTORS,83
EOF
dd if="$S/boot.vfat" of="$IMG" bs=512 seek=$BOOT_START conv=notrunc status=none
dd if="$S/root.ext4" of="$IMG" bs=512 seek=$ROOT_START conv=notrunc status=none

echo "== Done"
mdir -i "$S/boot.vfat" ::
sfdisk -l "$IMG"
du -sh "$R" | sed 's/^/root filesystem contents: /'
ls -lh "$IMG"
