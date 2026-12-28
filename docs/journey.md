# Gumstix Overo Fire + Tobi: bring-up journey

A Gumstix Overo Fire (OMAP3530, 512 MB RAM, 512 MB NAND, Wi2Wi W3CBW003C WiFi/Bluetooth)
on a Tobi expansion board, brought from its 2010–2011 software to a current stack:
U-Boot 2027.01, Linux 6.18 LTS and Debian 13 (trixie), all built on an Apple Silicon Mac.

The Tobi is PCB30002 **R3564** (silkscreen on the underside, partly under a label: `WO 50869`,
`15-32`, `BRD30002`: work order, built in week 32 of 2015, assembly). Schematic for that
revision: [PCB30002.pdf](https://pubs.gumstix.com/boards/TOBI/PCB30002-R3564/PCB30002.pdf), kept
outside the repo with the Eagle files (`PCB30002.sch.xml` lists every net and can be searched).
No schematic of the Overo itself turned up on Gumstix's site, only drawings and a one-page summary.

## Where it stands (2026-12-25)

| | Stock image (on NAND / first SD card) | Now (SD card built from this repo) |
|---|---|---|
| Bootloader | X-Loader 1.5.0, U-Boot 2010.09 / 2011.09 | U-Boot SPL + U-Boot 2027.01-rc5, Overo brought back on driver model (2020.07 before) |
| Kernel | 2.6.34 (NAND), 3.0 (2012 SD release) | 6.18.67 LTS, `omap2plus_defconfig` + voluntary preemption and three device-tree fixes (WiFi reset, CPU voltage, GPU clock) |
| Userspace | Ångström 2010.7 / 2011.03 | Debian 13 trixie armhf |
| Serial console | ttyS2 / ttyO2 | ttyS2, automatic root login |
| Ethernet (SMSC LAN9221) | ✓ | ✓ static 192.168.2.3/24 + DHCP, on a Pi-only link |
| WiFi (Marvell 88W8686, libertas) | ✓ | ✓ nReset fix + SDIO interrupts with the controller kept awake; 7–9 Mbit/s; US regulatory rules |
| Bluetooth (CSR BlueCore4, BT 2.0) | ✓ | ✓ attached on ttyS1 at 921,600 baud at boot; A2DP audio to a paired headset (Bose QC35), and as a speaker for a Mac or phone |
| Audio (TWL4030) | ✓ | ✓ out (headset driver) and in (AUX), loopback tested; mixer state on the card |
| Display (DVI via TFP410 on the HDMI connector) | GPE desktop in 2010 | ✓ console on an HDMI monitor (plain HDMI cable), 1280×720@60 |
| USB HOST port (EHCI + ULPI PHY) | — | ✓ high-speed devices only; keyboard/mouse work through a USB 2.0 hub |
| USB OTG port (MUSB + TWL4030) | ✓ host-only (2.6.34) | ✓ USB network gadget with NAT (`USB_OTG_MODE=peripheral`, default) or host-only; OTG role switching broken |
| GPU (PowerVR SGX530 rev 121) | — | ✓ OpenGL ES 2.0 through Mesa (EGL, GBM) on TI's closed DDK 1.17 userspace, 110 MHz; kmscube 50 fps at 720p |

**Network**: the Tobi's Ethernet is a point-to-point link to the Raspberry Pi 4 only
(board `192.168.2.3`, Pi `192.168.2.2`; `ETH_ADDRESS` in `configs/card.conf`). Everything else,
the Mac included, reaches the board over WiFi at `192.168.0.33` (DHCP from the home router).

The NAND still holds the original 2010–2011 software, untouched. The board's boot ROM tries
the SD card before NAND, so the new stack boots entirely from the card.

## Repo layout

| Path | What |
|---|---|
| `scripts/backup-overo.sh` | Back up the board (identity, every NAND partition, the 2010 rootfs as files) over SSH |
| `scripts/build-uboot.sh` | Build U-Boot (submodule `u-boot/`, branch `overo-2027` of the fork) in Docker |
| `scripts/get-linux.sh` | Fetch the pinned kernel (`configs/linux.version`) and apply `patches/linux/` |
| `scripts/build-linux.sh` | Build zImage, device trees and modules in Docker |
| `scripts/build-sgx.sh` | Build the GPU stack (TI's SGX kernel module and userspace, TI's Mesa, kmscube; `configs/sgx.version`) |
| `scripts/build-q3.sh` | Build Quake 3 (ioquake3 + gl4es on the GPU; `configs/q3.version`); game data not included |
| `scripts/build-d3.sh` | Build Descent 3 (open source engine with an OpenGL ES 2.0 renderer; `configs/d3.version`, `patches/d3/`); game data not included |
| `scripts/build-card.sh` | Build a bootable Debian SD card image, `out/overo-trixie.img` |
| `scripts/update-card.sh` | Update a running card over SSH from `out/` (kernel, and the GPU stack and games if built) |
| `scripts/mksdimg.sh` | Make an SD card image from the 2012 stock Ångström release |
| `configs/` | Kernel config fragment, card settings, files added to the root filesystem |
| `patches/` | Our U-Boot, Linux, GPU stack and game patches |
| `docker/` | Build environments (Ubuntu 24.04 + GCC 13 cross toolchain; Debian trixie for the rootfs and for Mesa) |

The kernel source, its build tree and modules live on a separate **case-sensitive APFS volume**
(`/Volumes/gumstix-linux`): the kernel has files and modules whose names differ only in case
(`xt_DSCP.c` / `xt_dscp.c`), which the Mac's default volume cannot hold.

## Rebuilding everything

```sh
scripts/build-uboot.sh       # out/u-boot/MLO, u-boot.img (rm -rf out/build/u-boot* after a submodule change)
scripts/get-linux.sh         # once, or after changing LINUX_TAG or patches
scripts/build-linux.sh       # out/linux/boot/zImage, *.dtb, modules.tar.gz
scripts/build-sgx.sh         # out/sgx/: GPU module and userspace (after build-linux.sh; SGX=yes)
scripts/build-q3.sh          # out/q3/: Quake 3 for /opt/ioquake3 (Q3=yes)
scripts/build-d3.sh          # out/d3/: Descent 3 for /opt/descent3 (D3=yes; replaces out/d3/)
scripts/build-card.sh        # out/overo-trixie.img (Debian base cached in out/cache/)

# or, to update the card that's in the board instead of writing a new one:
scripts/update-card.sh root@192.168.0.33 && ssh root@192.168.0.33 reboot

diskutil list                                  # find the card: check the size!
diskutil unmountDisk /dev/diskN
sudo dd if=out/overo-trixie.img of=/dev/rdiskN bs=4m status=progress
diskutil eject /dev/diskN
```

## Setting up a new card

What the card build already does: root logs in automatically on the serial console (ttyS2,
115200), SSH accepts the Mac's key (`~/.ssh/id_ed25519.pub` at build time) for root, Ethernet
is `192.168.2.3/24` (the Pi-only link), and the audio mixer settings, the Bluetooth attach
service, the en_US.UTF-8 locale, the WiFi regulatory country (`WIFI_COUNTRY`) and, if its
config file exists, WiFi (`WIFI_CONF`) are in place. What is left to do by hand, once per card:

**SSH from the Mac.** If ssh complains that the host key changed (a new card, or a rebuilt
Debian base), drop the old entry first: `ssh-keygen -R 192.168.0.33` (or `192.168.2.3` on
the Pi).

**Clock.** The card has no NTP client; the TWL4030 real-time clock (battery-backed on the
Tobi) keeps time. If it's wrong, set it once: `timedatectl set-time 'YYYY-MM-DD HH:MM:SS'`
(UTC), which sets the RTC too. Check with `hwclock -r`.

**WiFi.** The card build installs the WiFi config from `WIFI_CONF` in `configs/card.conf`
(default `~/.config/gumstix27/wpa_supplicant-wlan0.conf` on the Mac), outside this repo
because it holds the network key. With that file in place, a new card joins WiFi by DHCP on
first boot; without it, the build says so and the card has no WiFi. Make the file once:

- **From a board that's already on WiFi** (simplest):

  ```sh
  mkdir -p ~/.config/gumstix27
  scp root@192.168.0.33:/etc/wpa_supplicant/wpa_supplicant-wlan0.conf ~/.config/gumstix27/
  chmod 600 ~/.config/gumstix27/wpa_supplicant-wlan0.conf
  ```

- **From scratch**, on any Linux machine with `wpa_supplicant` (the board on Ethernet, or
  the Pi): `wpa_passphrase 'YOUR-SSID'` reads the passphrase as you type it and prints a
  `network={…}` block with the derived key (`psk=` followed by 64 hex digits). Keep that block
  but delete its `#psk="…"` line, which is the passphrase in plain text. Save it as the file
  above on the Mac, mode 600.

The hex key is as good as the passphrase for joining that network, so treat the file, and
the card images built from it (`out/`, git-ignored), as secrets.

To set up WiFi by hand on a card built without it:

```sh
wpa_passphrase 'YOUR-SSID' > /etc/wpa_supplicant/wpa_supplicant-wlan0.conf   # type the passphrase, then Enter
sed -i '/#psk=/d' /etc/wpa_supplicant/wpa_supplicant-wlan0.conf               # drop the plain-text copy
chmod 600 /etc/wpa_supplicant/wpa_supplicant-wlan0.conf
systemctl enable --now wpa_supplicant@wlan0
networkctl status wlan0        # address from the home router's DHCP (192.168.0.33 here)
```

(Every card has `/etc/systemd/network/30-wlan0.network` with `DHCP=yes`.)

**Bluetooth headphones.** Pairing lives in `/var/lib/bluetooth/` on the card, so a new card
pairs once. Put the headset in pairing mode, then in an *interactive* `bluetoothctl` (a
one-shot `bluetoothctl pair …` has no agent and fails with `AuthenticationFailed`):

```
agent on
default-agent
scan on                  # wait for the headset to show up, e.g. 04:52:C7:C3:86:F6
scan off
pair 04:52:C7:C3:86:F6
trust 04:52:C7:C3:86:F6  # lets it reconnect by itself when switched on
connect 04:52:C7:C3:86:F6
quit
```

Test: `aplay -D bluealsa:DEV=04:52:C7:C3:86:F6,PROFILE=a2dp /usr/share/sounds/alsa/Front_Center.wav`.
If `pair` or `connect` keeps failing (`br-connection-unknown`, "Operation already in
progress"), `remove` the device in `bluetoothctl`, reset the headset's pairing list, and pair
again. To carry a pairing to a new card instead, copy `/var/lib/bluetooth/00:19:88:0B:1A:56/`
(this board's adapter) from the old card and `systemctl restart bluetooth`.

**Bluetooth speaker** (a Mac or phone playing through the board's audio out). Nothing to
type on the board. About 75 s after power-on (once Bluetooth is up) the board is discoverable
and pairable for `BT_PAIRING_WINDOW` seconds (180 by default); to reopen the window later, run
`overo-bt-pair [seconds]` on the board. Pair from the Mac or phone (it shows up as "Speaker",
then "overo") and give the PIN `BT_PIN` (default `0000`, which Macs offer by themselves);
`overo-bt-agent` answers on the board's side. Then pick "overo" as the sound output.
`bluealsa-aplay` plays the stream to the audio out. Devices already paired reconnect at any
time, window or not. `journalctl -u overo-bt-agent` shows each pairing ("Passkey found") and
each audio connection it allowed.

To pair by hand instead (for example with the agent stopped): in an interactive
`bluetoothctl`, `agent KeyboardDisplay`, `default-agent`, `discoverable on`, `pairable on`,
pair from the other side, type the same PIN at `Enter PIN code:`, then `trust <address>`.

**USB network gadget** (with `USB_OTG_MODE=peripheral`). Plug the Tobi's mini-USB OTG port
into a computer: it shows up there as a wired network interface ("Overo network" on a Mac),
gets an address by DHCP (10.55.0.11 and up) and reaches the network through the board's
WiFi or Ethernet. Set that interface to DHCP on the computer. The board is `10.55.0.1` on its
side (`ssh root@10.55.0.1`).

**GPU.** Nothing to do: with `SGX=yes` (the default) `overo-sgx.service` loads the GPU
driver and starts the GPU at boot (`systemctl status overo-sgx`; `cat /proc/pvr/version`).
Test on the HDMI monitor from SSH: `kmscube -D /dev/dri/by-path/platform-omapdrm.0-card -v 1280x720`
(Ctrl-C to stop). The display (`omapdrm`) and the GPU (`pvrsrvkm`) are separate DRM devices,
`card0` and `card1` in whichever order they load, so name the display by path.

**Quake 3.** With `Q3=yes` the engine is in `/opt/ioquake3`; the game data isn't in the repo.
Copy `pak0.pk3` (from the CD's `baseq3/`) and `pak1.pk3`–`pak8.pk3` (the 1.32 point release,
from [ioquake3.org's patch data](https://ioquake3.org/?p=42) after agreeing to id's EULA) to
`/root/.q3a/baseq3/`, plug a keyboard and mouse into the HOST port hub, and run
`/opt/ioquake3/q3` from SSH. Console commands start with `/` (`/cg_drawFPS 1`); without it
they're chat. Benchmark: `/opt/ioquake3/q3 +set timedemo 1 +demo four`.

**Descent 3.** With `D3=yes` the engine is in `/opt/descent3`; the game data isn't in the repo.
It takes about 800 MB, more than a 2 GB card image has free, so first grow the root filesystem
on the running board: `overo-grow-root` (to the end of the card) or `overo-grow-root 4G`. Then
copy the `.hog` files, `missions/` and `movies/` from an installed game to `/root/descent3/`,
plug a keyboard and mouse into the HOST port hub, and run `/opt/descent3/d3` from SSH
(`-nointro` skips the movie, `-glstats` prints frame rates). Pilots, saved games and settings
go to `~/.local/share/Outrage Entertainment/Descent 3/`.

A gamepad or joystick has to be plugged in before the game starts. For a pilot created without
it, use "reset to defaults" once in the game's joystick configuration. Gamepad defaults (PS4
names): left stick turns and pitches, right stick rolls and slides up/down, R2/L2 forward and
reverse, d-pad slides, R1/L1 fire primary and secondary, cross flare, circle afterburner,
square/triangle next secondary/primary weapon, Share the map. Logitech X52 (Pro): stick turns
and pitches, twist rolls, hat slides, trigger and launch button fire primary and secondary;
assign the throttle to forward by hand if wanted. Its knobs and slider do nothing by default.

**Audio jacks.** Nothing to do: `alsa-restore` applies the saved mixer settings at boot.
Adjust with `alsamixer` and keep changes with `alsactl store`.

---

## The journey

### 2026-12-05: planning, before the COM arrived

- Inventoried the 2012 Gumstix release (Ångström 2011.03, kernel 3.0, U-Boot 2011.09, X-Loader).
  All ten files matched `md5sum.txt`.
- The Gumstix `mk2partsd` script no longer works: it is Linux-only and uses `sfdisk` geometry
  options removed from util-linux years ago. Wrote `mksdimg.sh`, which builds a card image
  without loop devices.
- Surveyed the modern options:
  - **Linux**: mainline still ships `omap3-overo-tobi.dts`.
  - **U-Boot**: Overo support was removed in **v2020.10** (commit `ed3294d6d1f9`, 2020-07-07),
    not for any hardware or security reason but because the board missed the driver-model
    (DM) conversion deadlines and nobody did the work. **v2020.07** is the last release with it,
    and it built cleanly with GCC 13.
  - **Userspace**: Debian's armhf port still supports the Cortex-A8.
- Found the [open PowerVR SGX driver project](https://github.com/The1TrueJoe/powervr_sgx):
  SGX530 is in bring-up there; the OMAP3530 has an older core revision (1.2.1) than their
  OMAP3630 test board (1.2.5), so this board could be a useful second data point later.

### 2026-12-09: first boots on the stock software

- **Tobi checks**: power supply and RTC battery good; the FTDI console enumerates over USB on
  its own power.
- **From NAND**: X-Loader 1.5.0 (2011) → U-Boot 2010.09 → Linux 2.6.34 → Ångström 2010.7,
  rootfs on JFFS2. Ethernet, WiFi, Bluetooth and audio all came up. The NAND showed ECC errors
  and JFFS2 CRC failures: 14 years of bit fade. Treat it as fragile.
- **From SD**: card image built from the 2012 release (on the Raspberry Pi 4; the workspace that
  first tried could not keep the rootfs symlinks). Kernel 3.0 and Ångström 2011.03 booted fine.
- **SSH**: the board's 2011 OpenSSH offers only `ssh-rsa` host keys and SHA-1 key exchange.
  Modern clients need, for this host only:

  ```
  Host overo
      HostKeyAlgorithms +ssh-rsa
      PubkeyAcceptedAlgorithms +ssh-rsa
      KexAlgorithms +diffie-hellman-group14-sha1
  ```
- WiFi (libertas, sd8686 firmware 9.70.7p0) connected; Bluetooth scan found headphones in
  pairing mode. Bluetooth 2.0 cannot see Bluetooth Low Energy devices at all.
- **Hardware caveat**: WiFi came and went until a u.fl antenna connector was pressed. Keep
  antenna cables free of strain and support the COM; suspect the hardware first if a radio
  disappears.

### 2026-12-10: backup, U-Boot, Linux 6.18, Debian

#### Backup

`scripts/backup-overo.sh` saved board identity, all five NAND partitions and the 2010 rootfs as
files (26,497 files) to `backups/` (not in git). Verified:

- the X-Loader's four redundant copies are identical and carry the right banner;
- the U-Boot dump carries `U-Boot 2010.09 (Oct 20 2010 - 10:11:49)`;
- the kernel uImage's header and data CRCs check out.

Die ID: `48220004000000000403d0a31900900b`. The rootfs read ran at about 120 kB/s (73 minutes).

> Bug found on the way: `ssh` inside a `while read` loop ate the loop's input, so the first
> backup stopped after one partition. Fixed with `< /dev/null`.

#### U-Boot 2020.07

- Built in Docker; first tested **without touching NAND**, by loading it from the old U-Boot:
  `fatload mmc 0 0x80800000 u2020.bin; go 0x80800000`. It booted the 2012 kernel (after
  `setenv mmcrootfstype ext3`, since its default is ext4).
- **Ethernet bug in U-Boot 2020.07**: TX worked, RX never did; the driver printed
  `MAC 00:00:00:00:00:00` or `ff:ff:ff:ff:00:00`. tcpdump on the Pi showed the board's ARP
  requests with the right source address and the Pi's replies going unanswered. Cause: the
  v2020.07 rework of `drivers/net/smc911x.c` ("Pass around driver private data") programs the
  chip with `priv->enetaddr`, which in non-DM mode never receives `ethaddr`. So the chip's RX
  filter holds garbage and drops unicast replies. Never fixed upstream: Overo was removed one
  release later, and the non-DM code in 2022. Fix:
  [`patches/u-boot/0001-…`](../patches/u-boot/0001-net-smc911x-program-the-chip-with-ethaddr-in-non-DM-mode.patch),
  committed on the submodule's `overo` branch.
- Also built a variant linked at `0x80008000` (`out/u-boot/xloader/u-boot.bin`), where the 2011
  X-Loader jumps (confirmed by disassembling its NAND copy). It turned out not to be needed
  (see below), but it's kept as a fallback.
- The build showed a false `-dirty`: git inside Docker sees different file owners and inodes
  than the Mac recorded, and U-Boot's `setlocalversion` doesn't refresh the index. Fixed by
  refreshing a throwaway copy of the index (`GIT_INDEX_FILE`).

#### Linux 6.18.67

- `omap2plus_defconfig` covers the board. Our additions are in `configs/linux-overo.config`:
  the `-overo` version suffix and `CONFIG_DYNAMIC_DEBUG`.
- **First boot stalled at 0.4 s, inside `__omap_hwmod_setup_all`.** `initcall_debug` and
  `omap_hwmod.dyndbg=+p` showed the last step as `mmc3: disabling clocks` (the OMAP's MMC3
  controller, by TI's numbering; unused on the Tobi). The culprit was
  **`earlycon`**: it writes to UART3 and busy-waits for the UART to be ready, and module setup
  apparently cuts a clock it depends on, so it spins forever. Without `earlycon` the same
  kernel boots straight through. (A missing `stdout-path` in the Overo DT was a suspect but
  turned out not to matter.) **Rule: don't use `earlycon` on this board.**
- A liveness check that doesn't depend on the console proved useful: `ip=192.168.2.3:::255.255.255.0::eth0:off`
  on the kernel command line, plus `ping` from the Pi.
- Booted the old ext3 rootfs with `init=/bin/sh`: serial, SD (high speed), Ethernet (MAC read
  from the chip), TWL4030 and I2C all fine.
- Note: 6.18 uses BCH8 ECC and a different NAND partition layout than the 2010 software.
  **Don't write NAND from this kernel** while the old contents matter.

#### Debian 13 card

- `scripts/build-card.sh` builds the root filesystem with `mmdebstrap` in a Debian trixie
  container. armhf maintainer scripts run under Docker Desktop's QEMU binfmt. The rootfs is
  packed into ext4 with `mke2fs -d`, never touching the Mac's filesystem.
- Boot partition (FAT32): `MLO`, `u-boot.img`, `zImage`, device trees and `uEnv.txt`. The
  kernel is loaded with `fatload`, so U-Boot never needs to read ext4 and kernels can be
  updated by copying files.
- **The board's boot ROM loads `MLO` from the SD card before NAND.** So the new U-Boot SPL
  runs straight from the card, and the NAND X-Loader is simply ignored. No NAND changes needed.
- First boot reached a login, but dbus and networkd failed with "Permission denied" on `/etc`.
  Cause: copying the rootfs overlay with `cp -a` stamped the Mac's owner (uid 501) and
  `0700` permissions onto `/` and `/etc`. Fixed: the overlay is now installed file by file
  as root:root 0644.
- The TWL4030 RTC still held January 2012; `timedatectl set-time` sets both clocks
  (`hwclock` is in `util-linux-extra` on trixie, now in the package list).

#### WiFi on 6.18: two device-tree bugs

1. **`mmc1: Failed to initialize a non-removable card`.** The W3CBW003C's nReset (gpio_16) is a
   fixed regulator used as `vqmmc`, defined without `enable-active-high`. So "enabled" means
   driven low: the MMC core held the module in reset exactly while probing it. Confirmed by
   adding the property from U-Boot (`fdt set /regulator-w3cbw003c-wifi-nreset enable-active-high`):
   `wlan0` appeared. Fix: `enable-active-high` at first; since 2026-12-22, after review
   upstream, the regulator is replaced by an `mmc-pwrseq-simple` node with
   `reset-gpios = <&gpio1 16 GPIO_ACTIVE_LOW>`:
   [`patches/linux/0001-…`](../patches/linux/0001-ARM-dts-ti-omap-overo-use-mmc-pwrseq-simple-for-the-WiFi-nReset.patch).
2. **`command 0x0006 timed out` … `Received CMD_RESP with invalid sequence`.** `cap-sdio-irq` is
   set but no wake-up interrupt for SDIO DAT1 is described, so `omap_hsmmc` misses the card's
   interrupts while runtime suspended, and responses arrive late. Removing `cap-sdio-irq`
   (polling mode) fixed scanning, and that was patch `0002` at first. It was later **replaced**:
   see "WiFi: polling vs interrupt mode" below.

With both, the board joined the home WiFi by DHCP and reached the internet. Setup used
`wpa_supplicant@wlan0` with `/etc/wpa_supplicant/wpa_supplicant-wlan0.conf` and a systemd-networkd
`.network` file with `DHCP=yes`.

#### Bluetooth on 6.18

`btattach -B /dev/ttyS1 -S 115200` (H4) brought the CSR chip up with its original address,
`00:19:88:0B:1A:56`; its reset line is fine. A scan found the headphones and a TV.
`overo-bluetooth.service` (in `configs/rootfs-overlay/`) runs it at boot. (Replaced on
December 15 by `hciattach` at 921,600 baud; see *Bluetooth headphones*.)

#### Display and USB

- **Display**: a plain HDMI cable from the Tobi to an HDMI monitor works. The connector carries
  DVI from the TFP410, so there's no audio. omapdrm brought up the console, with a login on `tty1`.
  Root has no password on the card (serial autologin and SSH keys only), so set one with
  `passwd` to log in at the monitor.
- **Resolution**: the monitor's EDID is read over the cable (`connected`, 1920×1080 down to
  640×480), and omapdrm picked **1920×1080 at 60 Hz** (148.5 MHz pixel clock), which the
  monitor displayed fine. The display controller reads every frame from memory: at 32 bits
  per pixel (`/sys/class/graphics/fb0/bits_per_pixel`) that is ~498 MB/s for 1080p60 vs
  ~221 MB/s for 720p60. Measured with `mbw -n 5 64` on an idle board (load average ≤ 0.6,
  console only), CPU memory copies are clearly slower at 1080p60:

  | mbw method | 720p60 (two runs) | 1080p60 | Change |
  |---|---|---|---|
  | MEMCPY | 181 MiB/s | 139 MiB/s | −23% |
  | DUMB | 170 MiB/s | 138 MiB/s | −19% |
  | MCBLOCK | 231 MiB/s | 194 MiB/s (median) | −16% |

  Repeat runs agree within 1–3%. Runs started right after boot, or disturbed by background
  work, read lower; check `uptime` first. So the console now runs at 1280×720@60:
  `optargs=video=DVI-D-1:1280x720@60` in `/boot/firmware/uEnv.txt` (connector name from
  `ls /sys/class/drm/`; active mode in `/sys/kernel/debug/dri/0/state`).
- **USB HOST port**: works, but **only for high-speed (USB 2.0) devices**. A flash drive
  enumerated at once; a wireless keyboard/mouse dongle (low/full speed) did not appear at all.
  The port is the OMAP3's EHCI through a ULPI PHY, with no companion controller for slower
  devices (the same rule as the BeagleBoard). Put a USB 2.0 hub in between, or use the
  mini-USB OTG port (MUSB handles all speeds).
- The kernel builds with `LOCALVERSION=` so the release stays `6.18.67-overo`; otherwise our
  patches, applied as uncommitted changes, make it `6.18.67-overo-dirty`.

### 2026-12-14: WiFi interrupt mode, USB OTG port

#### WiFi: polling vs interrupt mode

Polling showed up as `ksdioirqd/mmc1` in `top`, so we compared it with interrupt mode
(`cap-sdio-irq` kept) with the WiFi's SD controller (the OMAP's MMC2, `480b4000.mmc`, Linux
`mmc1`) held out of runtime suspend, so it never misses
the card's interrupts. The controller was kept awake with a udev rule setting
`power/control` to `on` for `480b4000.mmc` before libertas loads.

| | Polling (no `cap-sdio-irq`) | Interrupt mode + controller kept awake |
|---|---|---|
| `ksdioirqd` CPU, WiFi idle | 1.5% | 1.9–2.0% |
| `ksdioirqd` CPU, ping every 0.2 s | 2.1% | 2.8% |
| iperf3 Mac → board | **0.62 Mbit/s** | **7.3 Mbit/s** |
| iperf3 board → Mac | **0.73 Mbit/s** | **9.3 Mbit/s** |

Polling is about ten times slower: one 128 KB chunk per second, then nothing, because every
acknowledgement waits up to 10 ms for the next poll. Interrupt mode costs a little more CPU and
keeps the controller's clocks on, and is clearly the better trade. Even "idle", the radio
raises about 160 controller interrupts per second (beacons, other devices' broadcasts).

So patch `0002` was dropped, and `cap-sdio-irq` stays as in mainline. The udev rule is in
[`configs/rootfs-overlay/etc/udev/rules.d/50-overo-wifi-mmc.rules`](../configs/rootfs-overlay/etc/udev/rules.d/50-overo-wifi-mmc.rules).
A described SDIO DAT1 wake-up interrupt would let the controller suspend again. Tried on
2026-12-21: it works only with the bus 1 bit wide, which costs a quarter to a third of the
throughput, so the udev rule stays.

Also: the SSH client's `LANG` (here `en_GB.UTF-8`, from the Pi) made perl warn on the board,
which only had the C locale. The card build now installs `locales` and generates
`LOCALE=en_US.UTF-8` (`configs/card.conf`).

---

#### USB OTG port

With a mini-USB OTG adapter and the Logitech receiver, nothing appeared on 6.18 in OTG mode
(`mode = <3>` in the Overo device tree). With `phy_twl4030_usb`, `omap2430` and `musb_hdrc`
debug on:

- The cable is a real OTG cable: the TWL4030 saw the ID pin grounded
  (`twl4030_usb_irq: cable connected 1`) and MUSB logged `ID GND`.
- From `b_idle`, where MUSB sits after every unplug, the omap2430 glue's ID-ground path only
  records `A_IDLE`. It never calls `musb_set_host()`, and only with a gadget driver bound does it
  try `otg_set_vbus()`, which the TWL4030 PHY doesn't implement. On this board VBUS follows the
  MUSB session over ULPI, so no session means no VBUS. Current mainline has the same code.
- A patch starting the host session there got MUSB to `a_wait_vrise` with VBUS valid
  (`devctl 0x19`), but the device's connect interrupt never came, even with runtime PM kept off
  for MUSB and the PHY. So it was only half a fix, and we dropped it.
- The **2010 kernel (2.6.34) enumerated the receiver on the same port and cable**, so the
  hardware is fine. Its MUSB was built **host-only** (`musb_hdrc: version 6.0, musb-dma, host`).
- **Host-only on 6.18 works**: setting the port's `mode` to 1 at boot
  (`fdt set /ocp@68000000/target-module@480ab000/usb@0 mode <1>`) made the receiver appear on
  bus 2 at once. The cost is that the port can no longer be a USB device (peripheral).

The card build makes this a setting: `USB_OTG_MODE=host` in `configs/card.conf` (or `otg`,
`peripheral`) writes the fix-up into `uEnv.txt`, which U-Boot applies before booting.

### 2026-12-15: SD card writes, journal cap, audio, Bluetooth headphones

The persistent journal (`/var/log/journal`) had grown to 121.7 MB, mostly from the December 10
`mmc_core` debug flood. A drop-in caps it at 64 MB so a future log storm can't fill the card:
[`configs/rootfs-overlay/etc/systemd/journald.conf.d/50-overo-size.conf`](../configs/rootfs-overlay/etc/systemd/journald.conf.d/50-overo-size.conf)
(`SystemMaxUse=64M`). Applied to the running board with `systemctl restart systemd-journald`
and `journalctl --vacuum-size=64M`: 63.6 MB afterwards.

Writes to the SD card, from the sectors-written field of `/proc/diskstats` (`$10` for
`mmcblk0`, × 512 bytes):

| Window | Sectors written | Bytes | Rate |
|---|---|---|---|
| 13:09–14:22 UTC (73 min), mostly idle | 3,561 | ≈ 1.8 MB | ≈ 1.5 MB/h (≈ 36 MB/day, ≈ 13 GB/year) |

The window included the journald restart, the vacuum and an `scp`, so an idle hour is
probably lower. That is small for a 16 GB card, so the persistent journal stays during
bring-up (it keeps logs across hangs: `journalctl -b -1`). Avoid leaving high-volume debug
flags on; those are the real risk.

#### Audio

The TWL4030 codec works on 6.18; it only needs the right mixer routing. The stock 2010 image's
saved state (`/etc/asound.state` in `backups/…/nand-rootfs.tar.gz`) showed which:

- **Output** (Tobi audio-out jack): DAC2 → `HeadsetL/R Mixer AudioL2/R2` → `Headset`.
- **Input** (Tobi audio-in jack): AUX → `Analog Left/Right AUXL/AUXR Capture` →
  `TX1 Capture Route = Analog`.

The same controls set on 6.18 (control names unchanged):

```sh
amixer cset name='DAC2 Analog Playback Switch' on,on
amixer cset name='DAC2 Analog Playback Volume' 15,15
amixer cset name='DAC2 Digital Coarse Playback Volume' 2,2
amixer cset name='DAC2 Digital Fine Playback Volume' 50,50
amixer cset name='HeadsetL Mixer AudioL2' on
amixer cset name='HeadsetR Mixer AudioR2' on
amixer cset name='Headset Playback Volume' 3,3
amixer cset name='Analog Left AUXL Capture Switch' on
amixer cset name='Analog Right AUXR Capture Switch' on
amixer cset name='TX1 Capture Route' Analog
amixer cset name='TX1 Digital Capture Volume' 12,12
```

Tested: `speaker-test` (voice and sine) on the output, `arecord`/`aplay` from the input, and
a loopback (audio-out cabled to audio-in, 1 kHz tone recorded and checked with `sox … stat`).
The settings were saved with `alsactl store`; that state file is in the card overlay as
[`configs/rootfs-overlay/var/lib/alsa/asound.state`](../configs/rootfs-overlay/var/lib/alsa/asound.state),
so Debian's `alsa-restore` service applies it on every new card's first boot.

#### Bluetooth headphones (A2DP)

`bluez-alsa-utils` provides an ALSA device that plays to a Bluetooth headset. Pairing a Bose
QC35 (`04:52:C7:C3:86:F6`) worked, but playback stuttered with the chip at 115,200 baud, the
speed `btattach` used and the 2010 image used too (115200, no flow control, in its
`/etc/default/bluetooth`). SBC audio at A2DP's bitrate leaves no headroom on that link.

`hciattach -s 115200 /dev/ttyS1 csr 921600 flow` starts at 115,200, has the CSR chip switch
itself to 921,600, and turns on RTS/CTS flow control (the device tree already muxes uart2's
RTS/CTS pins). At that speed playback is clean:

```sh
aplay -D bluealsa:DEV=04:52:C7:C3:86:F6,PROFILE=a2dp /usr/share/sounds/alsa/Front_Center.wav
```

Pairing steps are in *Setting up a new card* near the top. Pairing hiccups along the way:
- `pair` from a one-shot `bluetoothctl` command fails with `AuthenticationFailed`: there is no
  pairing agent. In an interactive `bluetoothctl`: `agent on`, `default-agent`, `pair …`,
  `trust …`, `connect …`.
- After the failed attempts, `connect` kept failing (`br-connection-unknown`, avdtp
  "Operation already in progress"). Removing the device on the board (`remove …`), resetting
  the headset and pairing again fixed it.

The pairing keys live in `/var/lib/bluetooth/` on the card; with the device trusted, the
headset reconnects by itself when it's switched on.

Making it survive reboots took two more pieces in `overo-bluetooth.service`:
- **Reset the chip first.** It keeps 921,600 across a soft reboot, so the next attach at
  115,200 fails. `gpio_164` is the chip's nReset (GPIO bank 6, `49058000.gpio`, line 4; the
  `gpiochipN` number is looked up from sysfs). A 20 ms low pulse,
  `gpioset -t 20ms,0 -c gpiochip5 4=0`, brings it back to 115,200. (`gpiod` is in the card's
  packages for this.)
- **Check that hci0 came up, and retry if not.** The first attach after boot gets through the
  speed change but the kernel's first command times out (`hci0: Opcode 0x1003 failed: -110`,
  then `hardware error 0xfe`), and hci0 stays at address `00:00:00:00:00:00`. Loading
  `hci_uart` before the attach didn't change that. The unit's `ExecStartPost` waits up to 15 s
  for hci0's real address; otherwise the unit fails and systemd restarts it 2 s later, reset
  and all. The second attempt works: two "CSR build ID" lines per boot, both services
  active, and the headset reconnected and played after a soft reboot and after a power cycle,
  about a minute after boot finished. `bluetooth.service` starts
  only once that check passes. (On December 17 the first attach was traced to the boot window
  and the service now waits until 70 s after power-on; see that day.)

### 2026-12-16: WiFi regulatory database

The kernel had been refusing `/lib/firmware/regulatory.db` (`cfg80211: loaded regulatory.db
is malformed or signature is missing/invalid`) and running with the worldwide default rules.
The file is fine; the signature is the issue. Debian's `wireless-regdb` ships two signed
copies and selects one with `update-alternatives`: `regulatory.db-debian` (the default,
signed with a Debian key that only Debian's kernels carry) and `regulatory.db-upstream`
(signed by the wireless-regdb maintainer). A kernel built from upstream source trusts only
the certificates in `net/wireless/certs/`. Those include the current maintainer's (Chen-Yu
Tsai, added in December 2023 and backported to stable), so 6.18 needs no change.

The card build now runs, in the root filesystem:

```sh
update-alternatives --set regulatory.db /lib/firmware/regulatory.db-upstream
```

and writes `options cfg80211 ieee80211_regdom=$WIFI_COUNTRY` to
`/etc/modprobe.d/cfg80211.conf` (`WIFI_COUNTRY=US` in `configs/card.conf`; `cfg80211` is a
module in our kernel, loaded by `libertas`, so module options work). On the board after a
reboot: only `cfg80211: Loading compiled-in X.509 certificates for regulatory database` in
`dmesg`, no error, and `iw reg get` shows `country US: DFS-FCC` with the US frequency table.

Later the same day, the card build gained WiFi (`WIFI_CONF`, see *Setting up a new card*) and
a longer package list (rsync, lsof, curl, dialog, mc, links, vim, mbw, iperf3, sox). A fresh
card from it joined WiFi on first boot, took SSH with the key over WiFi, and showed
`country US` in `iw reg get`. Autologin is on the serial console only (`ttyS2`); the HDMI
console (`tty1`) asks for a login, which needs a root password (`passwd`).

`bluealsa-aplay.service` (from `bluez-alsa-utils`) failed at every boot, on both cards:
`Failed to set up user namespacing: Invalid argument`, `status=217/USER`. The unit sandboxes
itself with `PrivateUsers=`, which needs user namespaces (`CONFIG_USER_NS`), and
`omap2plus_defconfig` doesn't enable them. `bluealsa-aplay` is the receiving side (a phone
streaming *to* the board); playing to headphones goes through `bluealsa.service`, which works.
The card build masks it (`/etc/systemd/system/bluealsa-aplay.service` → `/dev/null`); on an
existing card: `systemctl mask bluealsa-aplay && systemctl reset-failed bluealsa-aplay`.

#### CPU voltage: 600 MHz was running on 1.2 V

The CPU runs at up to 600 MHz under our kernel (the 2010 software used 500). cpufreq
(`ondemand`) offered 125, 250, 500, 550 and 600 MHz, the OPP table in `omap34xx.dtsi`, but
VDD1, the MPU core supply from the TWL4030, never changed:

- `/proc/device-tree/cpus/cpu@0/` had no `cpu0-supply`, so cpufreq changed the clock only.
- `regulator_summary`: VDD1 at 1200 mV with no consumers.
- SmartReflex loaded but off (`/sys/kernel/debug/smartreflex/*/autocomp` = 0).
- `i2cget -f -y 0 0x4b 0xb9` (VDD1_VSEL; V = 0.6 V + VSEL × 12.5 mV): `0x30`, 1.2 V.

1.2 V is the 500 MHz voltage. TI's datasheet gives 550 MHz 1.27 V and 600 MHz 1.35 V
(±5%), so under load the CPU ran below spec, a recipe for rare, random faults. Thirteen other
OMAP3 boards in 6.18 (BeagleBoard, Pandora, N900, …) link the CPU to the TWL4030's VDD1
regulator (`vcc`); the Overo's device tree didn't.
[`patches/linux/0002-…`](../patches/linux/0002-ARM-dts-ti-omap-overo-add-the-CPU-supply-for-voltage-scaling.patch)
adds `cpu0-supply = <&vcc>;` to `cpu@0` in `omap3-overo-base.dtsi`. After it:

| | VDD1_VSEL | Voltage |
|---|---|---|
| 600 MHz (`yes > /dev/null`) | `0x3c` | 1.35 V |
| 550 MHz (stepping down) | `0x36` | 1.275 V |

and `regulator_summary` lists `cpu0-cpu0` under VDD1.

U-Boot, before Linux, is in spec: it runs the CPU at 500 MHz and leaves VDD1 at 1.2 V. Its
banner ("CPU-OPP2, L3-165MHz, Max CPU Clock 600 MHz") is fixed text per chip type in
`arch/arm/mach-omap2/omap3/sys_info.c`; "Max CPU Clock" is the chip's rating. The clock
U-Boot sets comes from the MPU DPLL table in `clocks_omap3.h` (ES2 and later rows):
MPU = sys_clk × M / (N + 1) / M2, which is 500 MHz for 12, 19.2, 26 and 38.4 MHz inputs and
600 MHz only for 13 MHz. This board's input is 26 MHz (`busybox devmem 0x48306D40 32`,
PRM_CLKSEL = 3), so M = 250, N = 12, M2 = 1: 500 MHz. U-Boot's TWL4030 setup on the Overo
(`twl4030_power_init()`) sets only VAUX3, VPLL2 and VDAC, never VDD1.

How long the chip may run at 600 MHz, from TI's datasheet (SPRS507H, October 2013, §3.3
*Recommended Operating Conditions*, "POH limitations"; POH = power-on hours):

- **Commercial parts** (Tj 0–90 °C): 100K POH total with under 23K of them at OPP5–OPP6,
  or 50K POH all at OPP5–OPP6, or 44K POH with any mix of OPP1–OPP6.
- **Extended-temperature parts** (`OMAP3530A`, Tj −40–105 °C), which this board has (the
  module's sticker reads `GS3503FE-R3358`: Gumstix's volume-order number for the Overo FE, a
  Fire built with extended-temperature components; work order 28253, 12-05):
  OPP5 and OPP6 are not supported, and total POH must stay under 50K. *But* if the junction
  never exceeds 90 °C, the commercial limits apply instead.
- OPP6 (720 MHz) exists only on high-speed-grade parts (part number ending in `72`).

On a desk the junction is nowhere near 90 °C, so the commercial limits apply. With `ondemand`
the CPU sits at 125 MHz when idle and reaches 600 MHz only under load, so 23K hours at OPP5
means over 2.5 years of continuous full load. Keeping 600 MHz is within spec here. In a hot
enclosure or outdoors, cap it at 550 MHz (OPP4).

### 2026-12-17: Bluetooth's first attach at boot

Every boot needed two or three attaches before hci0 came up, about 17 s each. Chasing it:

- **The failing attempts lined up with the busiest part of boot.** From
  `journalctl -o short-monotonic`: the attach started at 42 s, the chip answered at 49 s, the
  kernel's first command timed out at 51.5 s, all while `libertas` was up and wlan0 was
  associating; the retry at 72 s worked.
- **UART counters** (`grep '^1:' /proc/tty/driver/serial`, ttyS1): no overruns (`oe`). About
  one framing error (`fe`) per attach, on good attaches too: a normal side effect of the speed
  switch. Breaks (`brk`) only with failed attaches; most likely the chip restarting and
  talking at 115,200 again after its fault.
- **Reproducing it on a running board failed** with
  [`scripts/board/bt-attach-test.sh`](../scripts/board/bt-attach-test.sh) (reset + attach N
  times, with UART counters):

  | Condition | Attached |
  |---|---|
  | Quiet | 20/20 |
  | CPU hog (`yes > /dev/null`) | 10/10 |
  | WiFi traffic (iperf3 from the Mac) | 10/10 |
  | SD card reads (`dd if=/dev/mmcblk0 … iflag=direct`) | 10/10 |
  | WiFi `ip link set wlan0 down`/`up` with Bluetooth attached | still answered |
  | Service disabled at boot, started by hand 2 min later | first time |

  WiFi and Bluetooth share the Wi2Wi module's power-on line (the WiFi slot's `vmmc`), but it
  stayed on through WiFi down/up. ttyS1 uses DMA (`dma0chan30`/`31` in
  `/sys/kernel/debug/dmaengine/summary`), which SD reads didn't disturb.
- **`btmon` at boot** (a temporary unit writing `btmon -w` before the attach): the kernel
  sends Read Local Supported Features (`0x1003`) as its first command, with no HCI Reset before
  it. The chip says nothing for 0.77 s, then sends a CSR vendor event (`ff`, starting
  `c3 02 00 0d 00 0d 00 00 10 00 00 37 00 03 00`, which looks like a chip-initiated fault
  report, fault 0x37, raised 3 times; not confirmed) and `Hardware Error 0xfe`. So the speed
  switch itself works, and the chip faults on the first command after it.

The trigger inside the boot window is still unknown, but delaying the attach avoids it:
with `sleep 20` before the reset (attach at about 70 s), three boots out of three attached
first time. `overo-bluetooth.service` now waits until 70 s after power-on before the reset
(later starts don't wait) and gives up on an attach after 5 s instead of 15, keeping the
retry as a safety net.

Side notes: A2DP playback was choppy while that capture ran, most likely from `btmon` writing
every packet, audio included, to the SD card; remove such captures after use. The `0x0c03 failed: -110`
lines during the test script are the kernel's reset on close after hciattach is killed.

### 2026-12-17: CPU temperature

A boot log had `thermal thermal_zone1: Unable to get temperature, disabling!`. There are two
thermal zones:

- **`thermal_zone0`, `cpu-thermal`:** the OMAP3's own bandgap sensor (`ti-soc-thermal`,
  `48002524.bandgap`), which works. The driver warns at boot that "This OMAP thermal sensor is
  unreliable", so take absolute values as approximate. Readings at 600 MHz with
  `yes > /dev/null`, every 10 s: 62 °C idle, then 65, 68, 68, 68, 69, 69, 69, 69, 71, 69, 71.
  A quick rise that levels off: the sensor tracks real heating.
- **`thermal_zone1`, `bq27000-battery`:** a phantom. The HDQ one-wire driver (`omap_hdq`)
  can't search its bus, so it always reports a bq27000 fuel gauge (`01-000000000000` in
  `/sys/bus/w1/devices/`); `bq27xxx_battery_hdq` binds to it, every temperature read fails
  (`-19`, no such device), and after a few minutes the kernel disables the zone. The Tobi has no
  battery, so `configs/rootfs-overlay/etc/modprobe.d/overo-no-battery.conf` blacklists
  `omap_hdq` and `bq27xxx_battery_hdq`. After a reboot only `thermal_zone0` is left and the
  messages are gone. (`twl4030_ac` and `twl4030_usb` in `/sys/class/power_supply/` are the
  TWL4030's charger inputs; they stay. The Tobi itself is powered only from its power jack,
  3.5–5 V per its datasheet.)

The kernel's limits for `cpu-thermal` (`trip_point_*` in its sysfs directory): **80 °C passive**,
where it slows the CPU through the `cpufreq-cpu0` cooling device (4 steps), and **90 °C
critical**, where it shuts down cleanly. The 90 °C trip matches TI's condition for running an
extended-temperature OMAP3530 at 600 MHz (junction ≤ 90 °C, see *CPU voltage*), within the
sensor's error. On a desk, full load leaves about 9 °C before any slowdown.

### 2026-12-17: Bluetooth speaker

The other direction from the headphones: a Mac streaming to the board, played on the Tobi's
audio out, like a Bluetooth speaker.

- **User namespaces.** `bluealsa-aplay`, the player for incoming streams, sandboxes itself
  with `PrivateUsers=`, which failed on our kernel (see 2026-12-16). `CONFIG_USER_NS=y` is
  now in `configs/linux-overo.config` (`omap2plus_defconfig` already had `CONFIG_NAMESPACES`
  and the other namespace types) and the card build no longer masks the unit. After a kernel
  rebuild (delete `$LINUX_WORK/build/.config` first, so the fragment is merged again) and new
  modules, `systemctl --failed` is empty and `bluealsa-aplay` runs.
- **Device class.** With the board discoverable, neither a phone nor the Mac listed it.
  `bluetoothctl show`: `Class: 0x004c0000`, major class 0 (uncategorized) with Telephony,
  Capturing and Rendering service bits from the registered profiles. Phones hide
  uncategorized devices. `Class = 0x200414` in `/etc/bluetooth/main.conf` (Audio/Video,
  Loudspeaker, Audio service) fixed it: the Mac listed a speaker. The card build now sets it.
- **Legacy PIN pairing.** The Mac asked for a PIN (offering `0000`), and with a
  `NoInputNoOutput` agent the board dropped the connection (reason 2, ended locally). The
  CSR BlueCore4 is Bluetooth 2.0, older than Secure Simple Pairing (2.1), so every pairing
  uses a PIN; pairing with the Bose worked because BlueZ tries `0000` by itself when the
  board starts the pairing with a headset. With `agent KeyboardDisplay`, `bluetoothctl` asked
  for the PIN, `0000` on both sides paired, and `trust` made it stick.
- **Result:** the Mac lists "overo" with a speaker icon; music from iTunes plays out of the
  Tobi's audio out. (A 2.0 chip sends no name in its inquiry response, so the Mac first shows
  "Speaker", from the class, until it asks for the name.)

### 2026-12-18: Headless speaker pairing

Pairing the Mac needed someone at `bluetoothctl` to type the PIN. Now the board does it:

- **`overo-bt-agent.service`** runs `bt-agent` from `bluez-tools` (added to the packages) with
  `-p /etc/bluetooth/overo-pins`, a file of `<address, alias or *> <PIN>` lines. The card
  build writes `* $BT_PIN` there (mode 600). From the bluez-tools source: it answers a PIN
  request from the file (address, then alias, then `*`); without a terminal it accepts nothing
  else; and it allows a service connection only from a paired device.
- **`overo-bt-pairing.service`** runs `/usr/local/bin/overo-bt-pair` once when the adapter
  appears (both services are wanted by `bluetooth.target`, which systemd starts when hci0
  shows up). The script waits until the adapter is powered, then sets bluetoothd's
  `DiscoverableTimeout` and `PairableTimeout` to `$PAIRING_WINDOW` (from
  `/etc/default/overo-bluetooth`, written from `BT_PAIRING_WINDOW`) and turns `Discoverable`
  and `Pairable` on with `busctl`; bluetoothd turns them off when the time runs out. The same
  script, run by hand, reopens the window (`overo-bt-pair 60`).

Three things went wrong on the way:

- **`-c NoInputNoOutput` never got asked.** The Mac said "Connection rejected"; `btmon` showed
  the chip's `PIN Code Request` reaching bluetoothd (`MGMT Event: PIN Code Request`) and then
  nothing. Run in the foreground, the agent printed nothing either. The same had happened
  with `bluetoothctl`'s `NoInputNoOutput` agent the day before. With `-c KeyboardOnly`, an
  agent that can "type" a PIN, the foreground agent printed `Passkey found`, then allowed the
  Mac's A2DP (`…110d`) and AVRCP (`…110e`) connections, and the Mac played.
- **`-d` throws its output away.** Daemon mode closes stdout and stderr, so nothing reached the
  journal. The service runs it in the foreground; its prompts exist only for Secure Simple
  Pairing (2.1), which this chip can't do.
- **Shutdown waited 90 s** for `overo-bt-agent` to stop (bluetoothd had stopped first and the
  agent didn't exit). `TimeoutStopSec=5` in the unit.

Re-pairing needs both sides cleared: `bluetoothctl remove <address>` on the board and "Forget
This Device" on the Mac. If only one side forgets, the other still has the old link key and
they refuse each other.

Tested: removed on both sides, rebooted, the window opened on its own after boot, and the
Mac paired with `0000` and played with nothing typed on the board. On 2026-12-20 an older
MacBook paired the same way, and its volume keys set the playback volume on the board
(AVRCP volume, which bluealsa applies to the stream).

### 2026-12-20: USB network gadget

The OTG port as a USB network adapter: plugged into an older MacBook (USB-A, WiFi off), the
board gives it an address and NATs its traffic out through the board's WiFi. True dual-role
OTG isn't needed for this: the port only has to be a device, and the HOST port already covers
USB devices. So the card build now defaults to `USB_OTG_MODE=peripheral` (`mode <2>`).

Nothing in the kernel had to change. Our config already has the MUSB controller in dual-role
build (`CONFIG_USB_MUSB_DUAL_ROLE=y`), the configfs gadget framework with ECM, NCM and RNDIS
functions (`CONFIG_USB_CONFIGFS_ECM=y` and friends; the legacy `g_ether` module isn't built),
and nftables with NAT and masquerade (`NF_TABLES`, `NFT_NAT`, `NFT_MASQ`, `NFT_CT` as
modules).

The pieces, all in `configs/rootfs-overlay/`:

- **`/usr/local/bin/overo-usb-gadget`** builds a CDC-ECM gadget in configfs ("Overo
  network" from "gumstix27", Linux Foundation `1d6b:0104`) with fixed, locally administered
  MAC addresses (`02:00:4f:56:52:01` on the computer, `…:02` for `usb0`), so the computer sees
  the same interface every time, and attaches it to the controller (`musb-hdrc.1.auto`).
  `overo-usb-gadget stop` detaches it (see below). `overo-usb-gadget.service` runs it at boot; the card
  build enables it only in peripheral mode.
- **`/etc/systemd/network/30-usb0.network`**: `usb0` is `10.55.0.1/24`; networkd's DHCP
  server hands out `10.55.0.11`–`.30` with the board as router and DNS server;
  `IPMasquerade=ipv4` adds the nftables NAT.
- **`resolved.conf.d/50-usb0.conf`**: `DNSStubListenerExtra=10.55.0.1`, so systemd-resolved
  answers the computer's DNS queries.
- **`networkd.conf.d/50-forwarding.conf`**: `IPv4Forwarding=yes`. Forwarding has to be on
  for the interface the replies come in on (wlan0) as well as for usb0.

A host-mode card leaves out the last three files.

What went wrong on the way:

- **A cable plugged in before the gadget was attached was never seen.** With the gadget
  attached, the Mac showed nothing at all, not even in System Information; the controller
  stayed in `b_idle` (`/sys/bus/platform/devices/musb-hdrc.1.auto/mode`), although the power
  chip saw the 5 V (the PHY's `vbus` attribute said `on`, and its battery charger woke up).
  Unplugging and replugging enumerated it at once (`high-speed config #1`, `activate ecm`). So
  did a software replug, `echo disconnect`, then `connect`, to
  `/sys/class/udc/musb-hdrc.1.auto/soft_connect`, which the script now does after attaching.
  With that, a cable plugged in at boot connects by itself.
- **Removing the gadget with `usb0` up oopsed the kernel.** Detaching from the controller first
  and then removing the function shut `usb0` down after the gadget was gone; `u_ether`'s
  `eth_stop()` logs through `DBG()`, which is `dev_dbg(&dev->gadget->dev, …)`, and with the
  gadget NULL that dereferenced address `0x48` (oops in `dev_driver_string`, from `rmdir` in
  configfs). The debug call is compiled in because `omap2plus_defconfig` sets
  `CONFIG_USB_GADGET_DEBUG=y`. Taking `usb0` down first didn't help (the same oops on
  `systemctl restart`; most likely networkd set it up again). So `overo-usb-gadget stop` now
  only detaches the gadget from the controller, which is safe, and the next start reattaches
  the existing gadget; the ECM function is never removed while the system runs.

Tested on the MacBook with the board rebooted and the cable left in: DHCP address with router
`10.55.0.1`, `ping 10.55.0.1`, `ping 1.1.1.1` (NAT) and `curl -sI https://debian.org` (DNS and
HTTPS through the board); SSH to `root@10.55.0.1`. With the detach-only stop, `systemctl restart
overo-usb-gadget` comes back in `b_peripheral` with no oops.

### 2026-12-21: SDIO DAT1 wake-up (tried, not kept)

The udev rule from 2026-12-14 keeps the WiFi's SD controller (OMAP MMC2, `480b4000.mmc`,
Linux `mmc1`) from runtime-suspending, because a suspended controller missed the card's SDIO
interrupts (`command 0x0006 timed out`). The proper alternative is a wake-up interrupt on
the DAT1 pad, which the SDIO card pulls low to interrupt, so a suspended controller is
woken. Mainline does this for the OMAP3 EVM's mmc2 with
`interrupts-extended = <&intc 86 &omap3_pmx_core 0x12e>`; on the Overo, DAT1 of MMC2 is
pad `0x215e`, also offset `0x12e` from the core pin controller at `0x2030`. `omap_hsmmc`
takes the second interrupt as a dedicated wake IRQ, and OMAP3 can wake from the pad
directly (only am33xx needs DAT1 remuxed to a GPIO).

- **4-bit bus, rule removed:** the timeouts came back within a minute. The wake-up was wired
  correctly (`480b4000.mmc:wakeup` on pinctrl pad 302 in `/proc/interrupts`, and the PRCM
  I/O wake-up chain `pm_io` had fired), but its count stayed 0. In 4-bit mode an SDIO card
  can signal an interrupt on DAT1 only in the interrupt period between transfers, timed by
  the SD clock, which stops when the controller suspends; signalling without the clock
  (asynchronous interrupt) came with SDIO 3.0, newer than the Marvell 8686.
- **1-bit bus** (`fdt set /ocp@68000000/mmc@480b4000 bus-width <1>` in `uEnv.txt`, where
  DAT1 is a dedicated interrupt line the card can pull at any time): no timeouts, the
  wake-up interrupt counted up, and the controller went `suspended`/`active` by itself. But
  the bus ran at 25 MHz, 1 bit wide, and iperf3 dropped:

  | | 4-bit + udev rule | 1-bit + DAT1 wake-up |
  |---|---|---|
  | Mac → board | 8.33 Mbit/s | 6.59 Mbit/s (one 1 s stall) |
  | Board → Mac | 8.70 Mbit/s | 5.45 Mbit/s (flat 5.24 per second) |

Saving a few milliwatts of controller clock isn't worth a quarter to a third of the WiFi
throughput on a wall-powered board, so we rolled back to 4-bit with the udev rule and
dropped the device-tree patch. Not tried: `cap-sd-highspeed` to run the 1-bit bus at
48 MHz, if the 8686 supports SD high speed.

### 2026-12-21: Patches sent upstream

Both kernel patches were still needed in mainline (7.4 plus the start of the 7.5 merge window),
so they went to the OMAP device-tree maintainers as a two-patch series, from
`patches/upstream/v1/`:

1. **"ARM: dts: ti: omap: overo: fix polarity of the WiFi nReset regulator"**, with
   `Fixes: 94647a30124e ("ARM: dts: omap3-overo: Enable WiFi/BT combo")` (2014, where the
   regulator came from) and `Cc: stable@vger.kernel.org`. A 2015 patch (Laurent Pinchart,
   "Fix regulator enable GPIO polarity", never merged) read the regulator the other way and
   flagged the GPIO active low, which would keep "enabled" meaning "held in reset"; the
   cover letter mentions it.
2. **"ARM: dts: ti: omap: overo: add the CPU supply for voltage scaling"**, with the VDD1
   readings from 2026-12-16.

Both carry `Signed-off-by` from the sender and note that they were tested on 6.18.67. Recipients
from `scripts/get_maintainer.pl`: the OMAP device-tree maintainers (Aaro Koskinen, Andreas
Kemnade, Kevin Hilman, Roger Quadros, Tony Lindgren), the device-tree binding maintainers,
`linux-omap@vger.kernel.org` and `devicetree@vger.kernel.org`.

How it was sent, with b4 (`pipx install b4`) from a shallow mainline clone on the
case-sensitive volume (`/Volumes/gumstix-linux/mainline`):

```sh
git config b4.send-endpoint-web https://lkml.kernel.org/_b4_submit
patatt genkey                        # then add the [patatt] lines it prints to git config
b4 send --web-auth-new               # then: b4 send --web-auth-verify <string from the email>
b4 prep -n overo-fixes -f HEAD
git am ~/src/gumstix27/patches/upstream/v1/000*.patch
b4 prep --edit-cover                 # paste patches/upstream/v1/cover-letter.txt
b4 prep --auto-to-cc
b4 prep --check                      # only "Unknown commit id": the clone is shallow
b4 send --reflect                    # to yourself first
b4 send
```

Replies come by email; the thread is on lore:
<https://lore.kernel.org/linux-omap/20261221-overo-fixes-v1-0-7de627965441@gmail.com/T/>. A requested
change becomes a v2: amend the commits on the `b4/overo-fixes` branch and `b4 send` again.

### 2026-12-22: Upstream review, v2

Andreas Kemnade (OMAP device-tree maintainer) replied to patch 1: why is nReset a regulator in
the first place? A reset line in front of an SDIO card is described with `mmc-pwrseq-simple`.
He also suggested checking a wake-up interrupt (`interrupts-extended` with
`&omap3_pmx_core`).

v2 of patch 1 (`patches/upstream/v2/`, and in place of our local
`patches/linux/0001-…`) removes the `regulator-w3cbw003c-wifi-nreset` node and adds:

```dts
w3cbw003c_wifi_pwrseq: wifi-pwrseq {
	compatible = "mmc-pwrseq-simple";
	pinctrl-names = "default";
	pinctrl-0 = <&w3cbw003c_pins &w3cbw003c_2_pins>;
	reset-gpios = <&gpio1 16 GPIO_ACTIVE_LOW>;	/* gpio_16: WiFi nReset */
	post-power-on-delay-ms = <10>;
};
```

with `mmc-pwrseq = <&w3cbw003c_wifi_pwrseq>;` in `&mmc2` instead of `vqmmc-supply`. The pins
and the 10 ms delay move over from the regulator; the power-on line (gpio_54) stays the
`vmmc-supply` regulator, which already has `enable-active-high`. The power sequence holds the
module in reset until `vmmc` is on, then releases it. Our kernel has `CONFIG_PWRSEQ_SIMPLE=y`.
Patch 1 now carries `Suggested-by: Andreas Kemnade`; patch 2 is unchanged.

Tested on the board before sending: `omap_hsmmc 480b4000.mmc: allocated mmc-pwrseq`,
`mmc1: new SDIO card`, the libertas firmware and `wlan0` with its DHCP address; iperf3
9.26 Mbit/s Mac → board and 8.17 board → Mac; `ip link set wlan0 down`/`up` reconnects; and
a reboot.

For the wake-up interrupt, the reply pointed to 2026-12-21: wired up it never fires on the
4-bit bus with this pre-SDIO-3.0 chip, and the 1-bit bus that makes it work costs a quarter to
a third of the throughput, so it stays out of the series. The reply draft and the v2 cover
letter are in `patches/upstream/v2/`. Sent with b4: on the `b4/overo-fixes` branch,
`git reset --hard HEAD~2` (keeping b4's cover-letter commit), `git am` the v2 patches,
`b4 prep --edit-cover` with a "Changes in v2" section, then `--auto-to-cc`, `--check`,
`b4 send --reflect` and `b4 send` (b4 numbers it v2 by itself).

Andreas answered the reply: the regulator dates from when device trees were handled less
strictly and OMAP was an early adopter; and the wake-up question "needs some more careful
thoughts" (he had trouble with this chip too). Left open upstream: on mainline, without our
udev rule, mmc2 runtime-suspends and the WiFi stalls; the choices are the 1-bit bus, polling,
or keeping the controller awake, which has no device-tree property today.

An AI review bot (Sashiko) then suggested a `Fixes:` tag for patch 2:
`Fixes: 1e633d713b64 ("ARM: dts: OMAP34xx/35xx: Add CPU OPP table")`, the 2013 commit that
created `omap34xx.dtsi` with the 550 and 600 MHz operating points and switched
`omap3-overo.dtsi` to include it, with no `cpu0-supply`. Checked and agreed; the tag went out
as a reply on patch 2, where `b4 am` collects it when the series is applied. A v3, if one is
needed, should carry it in the commit message.

### 2026-12-22: U-Boot 2027.01, the Overo on driver model

U-Boot dropped the Overo in v2020.10 (commit ed3294d6d1f9) because it missed the driver-model
deadlines, which is why we started on v2020.07. Current master (v2027.01-rc5) still has a
leftover `TARGET_OMAP3_OVERO` Kconfig entry but no board code or defconfig. Its surviving OMAP3
boards show the way: the **OMAP3 EVM** (OMAP35x, TWL4030, the same SMSC LAN92xx Ethernet) and
the **IGEP00x0** (the same file layout as the old Overo code). Both use device trees from
Linux (`CONFIG_OF_UPSTREAM`, `dts/upstream/`), which already has `ti/omap/omap3-overo-tobi`.

The port, [`patches/u-boot/0001-…`](../patches/u-boot/0001-arm-omap3-add-the-Gumstix-Overo-back-on-driver-model.patch),
on branch `overo-2027` of the fork (the old `overo` branch stays as the v2020.07 fallback):

- **`board/gumstix/overo/`**, from the old `board/overo/`, with only what is board specific:
  pin muxing; the PoP memory timings by board revision (GPIOs 112, 113, 115) in SPL; TWL4030
  power and LEDs; the SDIO2 level-shifter detection; and the expansion board EEPROM (I2C3,
  0x51), now read with driver-model I2C, the board list a table instead of a long `switch`.
  It sets `expansionname`, `defaultdisplay`, `boardname` and a default
  `fdtfile=omap3-overo[-storm]-<board>.dtb`, and for boards with a LAN9221 sets up its GPMC
  chip select (CS5, 0x2C000000) and pulses its reset (GPIO 64).
- **`arch/arm/dts/omap3-overo-tobi-u-boot.dtsi`**: `stdout-path = &uart3`, and the LAN9221 as
  a plain `ethernet@2c000000` node for the DM `smc911x` driver. Linux describes it under the
  GPMC, which U-Boot doesn't probe on OMAP3; the OMAP3 EVM does the same.
- **`include/configs/omap3_overo.h`**: modelled on the EVM's, with `env/ti/mmc.h`, whose
  `envboot` imports `uEnv.txt` and runs `uenvcmd`, as our cards expect. Default load
  addresses come from the common TI settings (`loadaddr=0x82000000`, `fdtaddr=0x88000000`).
- **`configs/omap3_overo_defconfig`**: DM serial, GPIO, I2C, MMC and Ethernet, SPL with OF
  control loading `u-boot.img` from FAT, environment in `uboot.env` on the FAT partition
  (not NAND). NAND and USB are left out for now (`# CONFIG_SPL_NAND_SUPPORT is not set`).

Built with GCC 13: `MLO` 58 KB (the SPL limit is 60 KB, `0xec00`), `u-boot.bin` 530 KB. The
old Ethernet patch for v2020.07 isn't needed: the DM driver path works.

Tested in three steps, NAND untouched:

1. **Chainloaded** from the old U-Boot (`dcache off; mmc rescan; fatload mmc 0 0x80800000
   u2027.bin; go 0x80800000`): "Board revision: 1", "Recognized Tobi expansion board", the SD
   card in high-speed mode (48 MHz, 4-bit), the TWL4030 (`0x4a`, `0x4b`) on I2C bus 0, the
   EEPROM (`0x51`) and the HDMI DDC (`0x37`, `0x3a`, `0x50`) on bus 2, `expansionname=tobi`,
   `fdtfile=omap3-overo-tobi.dtb`, `ping 192.168.2.2` alive, and `boot` loaded `uEnv.txt`,
   ran `uenvcmd` and started 6.18.67.
2. **`MLO` and `u-boot.img` on a spare card**, built in the workspace: booted by themselves.
3. **The same from `scripts/build-uboot.sh`** in Docker, from the fork's branch: booted.

Linux sees RAM up to `0x9fdfffff`, 2 MB short of 512 MB, with the old U-Boot as well as the
new one, so it isn't caused by the port.

The Docker image gained `python3-setuptools`, `libgnutls28-dev` and `uuid-dev` for current
U-Boot's host tools. `scripts/build-uboot.sh` reuses an existing `out/build/u-boot*/.config`,
so remove those directories after switching branches.

### 2026-12-22: U-Boot 2027.01, memory, NAND (read) and USB

Seven more patches on top of the port, in `patches/u-boot/`, tested by chainloading
`2027.01-rc5-00008`, NAND untouched:

- **0002, memory size.** The first `MLO` reported `DRAM: 256 MiB` (Linux: 233 MB free). The
  SPL reads the board revision (GPIOs 112, 113, 115) to pick the memory timings, but it runs
  before driver model is up, so `gpio_request()` failed and the default (128 MB per chip
  select) was used. SPL now reads the GPIO4 input register directly: `DRAM: 512 MiB`, Linux
  487 MB free.
- **0003, NAND (read) and USB.** `nand`, `mtdparts` with the 2010 layout (`xloader`, `uboot`,
  `environ`, `linux` 4 MB, `rootfs`), and EHCI on the HOST port with USB storage and keyboard.
  The 2010 software wrote U-Boot, kernel and rootfs with **software** Hamming ECC (only the
  X-Loader with the boot ROM's hardware ECC), so the hardware ECC scheme gave "Bad compare"
  errors; `NAND_OMAP_ECCSCHEME_HAM1_CODE_SW` reads them cleanly. `nand read` + `crc32` match
  the backup in `backups/overo-20261210-0526/`: `uboot` `8da82578`, `linux` `bcff9dbc`. The
  X-Loader block reports ECC error -74 (wrong ECC scheme for it) but its data still matches
  (`ec7dd958`). The board code switches on the USB port power (GPIO 168).
- **0004, nop-phy without clocks** (generic, upstream candidate). The HOST port's ULPI PHY is a
  `usb-nop-xceiv` with no clocks in the device tree, and U-Boot's nop-phy driver failed with
  `Failed to get clk: -2`, so EHCI wasn't probed. Clocks are now optional.
- **0005, PHY reset in ehci-omap** (generic, upstream candidate). The driver-model EHCI driver
  looked the PHYs up but never reset or initialised them, so the PHY stayed in reset (its
  active-low reset GPIO 183 read as logical 1 in `gpio status`) and only the root hub was
  found. As the pre-DM driver did, the PHYs are now held in reset while the host is set up and
  released afterwards.
- **0006, USB host clocks.** `ehci_clocks_enable()` was only called from SPL, which has no
  USB; the board's `board_usb_init()` now calls it.
- **0007, USB keyboard and an unset `stdin`** (generic, upstream candidate). With the keyboard
  plugged in, `usb start` hung right after `USB KBD: register.`: the driver passes
  `env_get("stdin")` to `strstr()`, and with `stdin` unset that reads address 0, which on the
  OMAP3 is GPMC space and stalls the bus. It now leaves the console alone when `stdin` isn't
  set. Found with a debug build (`#define DEBUG` in `common/usb*.c`, `printf`s around the
  interrupt transfer) and a run with only the receiver plugged in.
- **0008, console variables**: the default environment sets `stdin`, `stdout` and `stderr` to
  `serial`.

Result: `usb start` finds the hub (Genesys 05e3:0608), the Logitech receiver (12 Mb/s, behind
the hub's transaction translator) and the Kingston stick (480 Mb/s); `ls usb 0:1` lists the
backup stick's ext4 partition; after `setenv stdin serial,usbkbd`, typing on the USB keyboard
works alongside the serial console.

### 2026-12-23: The SGX530 GPU, OpenGL ES on the HDMI display

The last part of the chip we hadn't touched: the PowerVR SGX530 (rev 121 on the OMAP3530;
OpenGL ES 2.0). Mainline has no driver for it: Imagination's open driver (`drm/imagination`,
Mesa's Vulkan driver, OpenGL through Zink) covers Rogue and newer, and they expect SGX to need
a driver of its own. 6.18 does describe the GPU (`gpu@0`, `"ti,omap3430-gpu",
"img,powervr-sgx530"`, under `target-module@50000000`), with no driver to bind to it. We went
for the closed route first.

**The stack.** TI still maintains a matching set for its SGX parts, and both halves keep an
OMAP3530 target (`ti343x_linux`) although TI's Yocto recipes no longer list the OMAP3:

| Layer | What | Pinned (`configs/sgx.version`) |
|---|---|---|
| Kernel module | TI's DDK 1.17.4948957 kernel side, `pvrsrvkm.ko` (GPL/MIT) | `omap5-sgx-ddk-linux`, `1.17.4948957/mesa/k6.1`, `cfcc733` (2026-09, kernels 6.13+) |
| Closed userspace | `pvrsrvctl`, `libsrv_um`, `libGLESv2_PVR_MESA`, shader compiler (`libglslcompiler`, `libusc`), `libpvr_dri_support`; armhf, glibc 2.34+ | `omap5-sgx-ddk-um-linux`, `1.17.4948957/mesa/glibc-2.35`, `84a396a` (2024-10) |
| Mesa | TI's fork with the `sgx` Gallium driver: libEGL, libgbm, GLES 1/2 | `StaticRocket/mesa`, `powervr/24.0.1` |
| Test | kmscube (DRM/KMS + GBM) | `mesa/kmscube` |

The display controller (`omapdrm`) and the GPU (`pvrsrvkm`) are separate DRM devices. A
program opens the display; Mesa loads the driver named after it, `omapdrm_dri.so` (the SGX
driver), which renders through the GPU's device; finished frames go to the display as shared
buffers (dma-buf). `pvrsrvctl --start` loads the GPU's firmware (the microkernel) and checks
that userspace and module are one build: `PVR_K: UM DDK-(4948957) and KM DDK-(4948957) match.`

What it took, in order:

- **Voluntary preemption.** The module refuses to build otherwise (`A preemptible Linux kernel is
  required when using workqueues`); `omap2plus_defconfig` has `PREEMPT_NONE`.
  `configs/linux-overo.config` now sets `CONFIG_PREEMPT_VOLUNTARY=y`.
- **[`patches/sgx/0001`](../patches/sgx/0001-omap-add-the-SGX530-rev-121-timing-settings.patch).**
  TI's branch keeps the `ti343x_linux` target but lost its timing block in `sysconfig.h`
  (`SYS_SGX_CLOCK_SPEED` undeclared); added with the AM335x timer values.
  [`0002`](../patches/sgx/0002-kbuild-read-the-kernel-version-from-the-source-tree.patch) lets
  the build read the kernel version from an `O=` build tree.
- **The library interface.** With the head of TI's userspace branch, EGL failed:
  `undefined symbol: PVRDRIRegisterVersionedCallbacksV0`. On 2026-11-12 TI merged the SGX and
  Rogue DRI layers ("unify sgx and rogue dri layers"), and `libpvr_dri_support` now exports only
  `…V2`, which the `sgx` driver in their Mesa doesn't call. The release before it, `84a396a`
  (also what TI's Yocto layer pins), exports V0 and works.
- **Device numbers.** `card0` and `card1` swap with load order: kmscube on the GPU's device
  says "does not look like a modeset device". Name the display by path
  (`/dev/dri/by-path/…omapdrm…`).
- **Contiguous memory.** At the monitor's 1080p, kmscube failed in `cma_alloc` (2025 pages,
  a 7.9 MB frame; ~4 MB of the default 16 MB free). `cma=96M` in `optargs` (now in
  `OPTARGS`): reserved at `0x99800000`, out of 512 MB.
- **The GPU clock.** Linux leaves `sgx_fck` at CORE_CLK / 6 = 55.33 MHz
  (`/sys/kernel/debug/clk/sgx_fck/clk_rate`); the OMAP35xx is rated for CORE_CLK / 3 =
  110.67 MHz with the core at OPP3 (L3 166 MHz). The first try,
  `assigned-clocks = <&sgx_mux_fck>`, left the target module in deferred probe for good:
  `sgx_mux_fck` is part of the composite `sgx_fck` and never registered as a clock of its own.
  On `sgx_fck` it works:
  [`patches/linux/0003`](../patches/linux/0003-ARM-dts-ti-omap-overo-run-the-SGX530-at-110-MHz.patch)
  (`assigned-clock-parents = <&core_d3_ck>` on `&sgx_module`, for all OMAP35xx Overos). The
  driver's `SYS_SGX_CLOCK_SPEED` (timer and hang-recovery timing) is set to match.

Result: `GL_RENDERER` "PowerVR SGX 530", `GL_VERSION` "OpenGL ES 2.0 build 1.17@4948957".

| kmscube | 55 MHz | 110 MHz |
|---|---|---|
| 1280×720 | 28 fps | 50 fps |
| 1920×1080 | — | 19 fps |

Doubling the clock nearly doubled 720p, so the GPU is the limit. 1080p has 2.25 times the
pixels (50 / 2.25 ≈ 22): the SGX530 is fill-rate bound, and 720p is the comfortable size.

`scripts/build-sgx.sh` builds it all (the module in the kernel's build image, against
`$LINUX_WORK/build`; userspace in `docker/sgx.Dockerfile`, Debian trixie cross-building for
armhf) into `out/sgx/`. With `SGX=yes` the card build installs it under `/usr/local` and
enables `overo-sgx.service` (`modprobe pvrsrvkm`, `pvrsrvctl --start --no-module`).

### 2026-12-23: Quake 3

To celebrate the GPU: Quake III Arena, from the Loki CD's `pak0.pk3` plus the 1.32 point
release's `pak1`–`pak8` (the CD only ever had `pak0`; no installer or CD key needed for local
play). The engine is current ioquake3, cross-built for armhf against trixie's SDL2, whose
KMS/DRM driver draws straight to the HDMI output through our Mesa's GBM and EGL; keyboard and
mouse come from the HOST port hub.

- **The OpenGL2 renderer on OpenGL ES 2.0** (`cl_renderer opengl2`, `r_preferOpenGLES 1`, in
  ioquake3 since 2024) started: `GL_RENDERER: PowerVR SGX 530`. But it compiled 114 GLSL
  programs in 129 s at startup and then ran at about **1 fps**: far too heavy for the SGX530.
- **The original renderer through gl4es** is what OMAP3 handhelds (OpenPandora) used: `opengl1`,
  with gl4es translating its OpenGL 1.5 into OpenGL ES 2.0. That renderer only asks for a
  desktop OpenGL 1.1 context, which our EGL can't create (`EGL_BAD_PARAMETER` in `eglBindAPI`).
  [`patches/ioq3/0001`](../patches/ioq3/0001-sdl-OpenGL-ES-2.0-context-for-the-fixed-function-renderer.patch)
  makes it ask for an OpenGL ES 2.0 context first with `r_preferOpenGLES 1`, and the launcher
  sets `SDL_VIDEO_GL_DRIVER` to gl4es's `libGL.so.1`: with EGL 1.4, SDL looks functions up in
  that library before asking EGL, so the renderer gets gl4es's OpenGL on SDL's ES context.
  Startup takes seconds, and it's playable.
- **Sound.** SDL's ALSA output underran constantly, at any resolution, with a bigger buffer
  (`s_sdlDevSamples 2048`) and with a frame cap. OpenAL Soft (`libopenal1`, which ioquake3
  prefers when present) with 4 × 1024 frames at 22 kHz plays cleanly
  (`configs/q3/alsoft.conf`, through `ALSOFT_CONF`).

`timedemo` on demo `four` (1260 frames; sound off, one change at a time):

| Setting | fps | Frame time min / avg / max (ms) |
|---|---|---|
| 800×600 | 15.8 | 31 / 63.5 / 136 |
| 800×600, `r_picmip 2` | 17.0 | 32 / 58.8 / 132 |
| 800×600, no dynamic lights or marks | 19.1 | 27 / 52.5 / 120 |
| 640×480 | 24.6 | 24 / 40.7 / 87 |
| 640×480 and all of the above | 24.6 | 26 / 40.6 / 88 |

At 800×600 the GPU's fill rate limits it; at 640×480 lighter textures and fewer effects gain
nothing, so there the CPU (game code, gl4es, the driver) is the limit and the full settings
are free. The launcher (`configs/q3/q3`) defaults to 640×480. `timedemo` is cheat-protected,
so it is set on the command line, before a map loads.

`scripts/build-q3.sh` builds it (ioquake3 and gl4es pinned in `configs/q3.version`, in the
trixie cross-build image) into `out/q3/`; `Q3=yes` puts it on the card as `/opt/ioquake3`.
SDL2 pulls in Debian's `libgbm1`, which would shadow our Mesa's in `/usr/local/lib`, so
`/etc/ld.so.conf.d/00-usr-local.conf` puts `/usr/local/lib` first.

### 2026-12-25: Descent 3

A Christmas project: Descent 3 from the Loki CDs, with the engine that was open-sourced in 2024
([DescentDevelopers/Descent3](https://github.com/DescentDevelopers/Descent3), pinned in
`configs/d3.version`). The game's data needed room, so `overo-grow-root` grows the root
partition and filesystem while the board runs from them.

**The renderer.** The engine asks for desktop OpenGL 3.2, sends one draw call per polygon, and
does fog and gamma (`pow()`) for every pixel. The SGX530 has OpenGL ES 2.0 and little fill
rate, so [`patches/d3/0001`](../patches/d3/0001-Add-an-OpenGL-ES-2.0-renderer-gles.patch) adds
a second backend (`-gles`): polygons with the same state go into one draw call, there is a
small shader for each combination of textures and fog, fog is computed per vertex, and gamma is
worked into the textures and vertex colours beforehand. Sound goes through OpenAL Soft (`0002`),
as with Quake 3, and the VFP runs in its fast mode (`0003`).

It built, started, played sound, and drew only white outlines and a red loading bar. What it
took from there:

- **Every texture was black.** Wrong guesses first: a gamma of 0 (it was 1.50) and a texture
  format the SGX can't handle (a probe with 40 combinations passed). A test scene on the
  board showed textures reading as all zeros, alpha too, while an "incomplete" texture would
  be opaque black. A trace of the GL calls had the answer: the driver's texture names start at
  `0x11171`, and the engine kept them in 16 bits. `0x222e2` became `0x22e2`, a new and
  empty texture. Desktop drivers count from 1, so it never showed. Multiplying the names by
  `0x11171` with a software GPU reproduced the board's wrong colours exactly.
- **Black patches in movies.** The 16-bit movie decoder read motion vectors as plain `char`,
  which is signed on x86 and unsigned on Linux for ARM, so blocks copied from the left or from
  above came from the wrong place (`0004`). Everything is built with `-fsigned-char` now.
- **Movie sound, first the decoder.** Each block lost its first two samples and decoded two
  bytes past its end; uncompressed sound and silence were broken as well (`0004`).
- **Movie sound, then a warble.** Our own bug. OpenAL Soft's wave writer (`drivers = wave` in
  `alsoft.conf`) recorded it, so it wasn't the sound card running dry. Against ffmpeg's
  decoding of the same movie, the recording had no gaps, but skipped 24 samples every 1024. MVE
  movies carry a "start sound" command in every frame. SDL ignores the repeats; OpenAL starts
  a playing source over and drops what it had read ahead. Starting it only when it isn't
  playing cured it.

The movies now play at their full 30 fps with clean sound, and the game plays well: in a minute
of the first level at 640×480 (`-glstats`, averages over 5 s) **20–36 fps, 27 on average**, with
370–730 polygons a frame in 55–140 draw calls. The menus stay at 19.5 fps whether they draw 440
or 1,270 polygons, so something other than the polygon count holds them there.

**Gamepads.** A PS4 controller on USB needs no extra driver (`hid-generic`), but in the game no
control was bound and the ship flew off by itself. Three causes, fixed in `0005`: a pilot created
without a joystick keeps empty joystick bindings; as a plain joystick, the controller has its
triggers on the axes that the game binds to roll and slide, and a trigger at rest reads as fully
over; and assigning an axis took the first one that was over, which was always a trigger. The
game now uses SDL's gamepad layout, and takes the axis that moves.

**Logitech X52 Pro** (2026-12-27). The trigger didn't fire, and the ship drifted to the right.
The stick has 39 buttons and the game room for 32: assigning a button read past the end of the
list, where the trigger's start time is, and bound the trigger to a "button 33" that never fires.
The drift was a throttle knob, which the defaults use for roll or slide. Both in `0006`.

`scripts/build-d3.sh` builds it in the trixie cross-build image into `out/d3/`; `D3=yes` puts it
on the card as `/opt/descent3`.

## Debugging notes worth keeping

- **Two numberings for the SD/MMC controllers.** TI's documentation, the hwmod names and the
  device tree count the OMAP3's controllers from 1; Linux counts the hosts it registers from 0:

  | OMAP controller | Address | Linux host | On the Tobi |
  |---|---|---|---|
  | MMC1 | `4809c000.mmc` | `mmc0` | microSD card (`mmcblk0`) |
  | MMC2 | `480b4000.mmc` | `mmc1` | Wi2Wi WiFi over SDIO (`mmc1:0001:1`) |
  | MMC3 | `480ad000.mmc` | — | unused (disabled in the device tree, so no device at all) |


- **Stopping U-Boot**: both U-Boots have a 0-second countdown, so press space repeatedly
  *before* power-on.
- **Chainloading a U-Boot**: `dcache off; mmc rescan; fatload mmc 0 0x80800000 u2020.bin; go 0x80800000`.
- **U-Boot's `gpio status` shows logical values**: an active-low reset line at `1` is asserted.
- **Device-tree experiments without rebuilding**: add `fdt addr ${fdtaddr}; fdt resize 512; fdt set …`
  or `fdt rm …` before `bootz` in `uEnv.txt`'s `uenvcmd`. Keep a `uEnv.txt.orig`.
- **Dynamic debug** is on in our kernel: e.g. `omap_hwmod.dyndbg=+p` on the command line, or
  `echo 'module mmc_core +p' > /sys/kernel/debug/dynamic_debug/control` at runtime. The latter
  logs every SD command, root filesystem included, and floods the log, so turn it off again.
- **`hciattach -n` stays in the foreground** (as `btattach` does by design); it holds the line
  discipline. Without `-n` it forks, and systemd needs `Type=forking`.
- **hciattach's "Device setup complete"** is printed through buffered stdout, so under systemd
  it may not reach the journal. Check `hciconfig hci0` for a non-zero address instead.
- **Hearing whether bad sound is made or played badly**: OpenAL Soft with `drivers = wave` and
  `[wave] file = …` in its config records what a program plays. If the recording is clean, look
  at the sound card and CPU load; if not, at the program.
- **Porting x86 code**: plain `char` is unsigned on Linux for ARM (`-fsigned-char` makes it
  signed), and GL object names can be any 32-bit number.
- **The Tobi can't detect a monitor being plugged in**: the HDMI connector's hot-plug pin isn't
  wired (R3564 schematic). The monitor's EDID can still be read, over I2C3.
- `head -2 /sys/kernel/debug/mmc1/regs` shows whether the WiFi controller polls or uses interrupts.

## Completed

- [x] Display: works with an HDMI monitor and a plain HDMI cable.
- [x] Display resolution: 1080p60 works; set to 1280×720@60 with `video=` in `uEnv.txt`.
- [x] Card build: `OPTARGS` in `configs/card.conf` (default `video=DVI-D-1:1280x720@60`),
      written to `uEnv.txt` as `optargs`.
- [x] Keyboard/mouse: work through a USB 2.0 hub on the HOST port (tested on the console).
- [x] OTG port: works host-only (`USB_OTG_MODE=host`), as in 2010.
- [x] Measure the display's memory-bandwidth cost: copies 16–23% slower at 1080p60 than 720p60.
- [x] WiFi polling vs interrupt mode: interrupt mode + udev rule, ~10× the throughput.
- [x] Bluetooth headphones: A2DP at 921,600 baud with flow control, reset + attach at boot.
- [x] Wireless regulatory database: use Debian's upstream-signed copy; country from `WIFI_COUNTRY`.
- [x] Bluetooth attaches first time at boot (waits until 70 s after power-on; retry kept).
- [x] Bluetooth speaker: a Mac plays to the Tobi's audio out (`CONFIG_USER_NS`, `bluealsa-aplay`).
- [x] U-Boot 2027.01-rc5 with the Overo on driver model: chainloaded, then MLO + u-boot.img from
      the card, Debian boots (2026-12-22).
- [x] GPU: PowerVR SGX530 with TI's DDK 1.17 and TI's Mesa, OpenGL ES 2.0 on the HDMI
      display; 110 MHz, kmscube 50 fps at 720p (2026-12-23).
- [x] Quake III Arena: ioquake3 + gl4es on the SGX530, 24.6 fps at 640×480, sound through
      OpenAL (2026-12-23).
- [x] Descent 3: engine with our OpenGL ES 2.0 renderer on the SGX530, 27 fps on average in
      the first level at 640×480; movies and sound (2026-12-25); PS4 controller and
      Logitech X52 Pro on USB (2026-12-27).
- [x] U-Boot 2027: 512 MiB detected, NAND reads match the backup, USB host with storage and
      keyboard (2026-12-22).
- [x] Patches 0001 (WiFi nReset) and 0002 (CPU supply) sent upstream with `b4`.
- [x] SDIO DAT1 wake-up for the WiFi's SD controller: works only on a 1-bit bus, too slow;
      kept the udev rule (see 2026-12-21).
- [x] USB network gadget on the OTG port, with DHCP and NAT for the computer.
- [x] `CONFIG_USB_GADGET_DEBUG` off (checked after a kernel rebuild: no gadget debug lines).
- [x] `twl4030_charger` blacklisted: no more "battery temperature out of range".
- [x] Headless speaker pairing: PIN agent (`bt-agent`) and a pairing window after boot.
- [x] CPU temperature readable (`thermal_zone0`); phantom battery gauge (`thermal_zone1`) blocked.
- [x] U-Boot's CPU clock checked: 500 MHz on 1.2 V (26 MHz input), in spec.
- [x] CPU voltage: 600 MHz ran on 1.2 V; patch 0002 lets cpufreq set VDD1 (1.35 V at 600 MHz).
- [x] WiFi in the card build (`WIFI_CONF`, kept outside the repo). Verified on a fresh card on
      2026-12-16: joined WiFi on first boot, SSH with the key, `iw reg get` shows `country US`.

## Open items

- [ ] Follow up on the upstream series (v1 sent 2026-12-21, v2 2026-12-22, `patches/upstream/`, [thread](https://lore.kernel.org/linux-omap/20261221-overo-fixes-v1-0-7de627965441@gmail.com/T/)): answer
      review on the linux-omap list, send a v2 with `b4` if asked; once merged, drop
      `patches/linux/0001` and `0002` when `configs/linux.version` moves past it.
- [ ] U-Boot: move `overo-2027` from v2027.01-rc5 to the v2027.01 tag when it is released.
- [ ] U-Boot: Overo Storm (DM37xx) and the other expansion boards: an `-u-boot.dtsi` for each
      device tree, or a FIT with several; today one build for the OMAP3530 on a Tobi.
- [ ] U-Boot: send the Overo port upstream (with `Signed-off-by`), and the generic fixes
      on their own: nop-phy without clocks (0004), ehci-omap PHY reset (0005), usb_kbd unset
      `stdin` (0007).
- [ ] U-Boot: NAND writes stay off until the 2010 contents no longer matter (the 2010 layout
      uses software Hamming ECC; Linux 6.18 uses BCH8).
- [ ] Possible: drop the `xloader/u-boot.bin` variant (only for the 2011 X-Loader in NAND,
      which the boot ROM never reaches while a card has `MLO`).
- [ ] Descent 3: possibly some lag with the X52 Pro (2026-12-27); find out whether it's the frame
      rate or the controls. (Xbox-type controllers would need `xpad` in the kernel.)
- [ ] Possible, Descent 3: what limits the frame rate (20–36 fps in the first level).
- [ ] Descent 3: offer the fixes upstream: 32-bit texture names, the movie decoder and movie
      sound (`patches/d3/0004`), perhaps the OpenGL ES 2.0 renderer.
- [ ] SGX530: glmark2-es2-drm for a broader benchmark; the GPU under load with the CPU
      temperature watched; whether TI's Mesa catches up with the V2 userspace (`configs/sgx.version`).
- [ ] SGX530, open route: the kernel side is readable source already; the closed part is the
      userspace (GLES, shader compiler). Survey Maemo Leste's and openpvrsgx's work on the
      same core (N900: SGX530 rev 121) before deciding anything.
- [ ] Report the `u_ether` oops upstream (`DBG()` through a NULL `dev->gadget` in
      `eth_stop()` when the function is removed with the interface up; 2026-12-20).
- [ ] Possible: cap the CPU at 550 MHz if the board ever runs hot (see *CPU voltage*: on an
      extended-temperature part, 600 MHz is only supported while the junction stays ≤ 90 °C).
      The kernel already slows the CPU at 80 °C and shuts down at 90 °C (see 2026-12-17,
      *CPU temperature*); it read 71 °C after two minutes of full load at 600 MHz.
- [ ] `omap_intc_handle_irq: spurious irq!` now and then (three sightings, no visible effect):
      an interrupt that was gone by the time the kernel read it. Check whether it lines up
      with Bluetooth or WiFi activity if it gets more frequent.
- [ ] Bluetooth: the chip faults on its first command when attached during boot (CSR fault
      0x37 in a vendor event, then hardware error 0xfe). Worked around by attaching at 70 s;
      the boot-time trigger is still unknown (see 2026-12-17).
- [ ] Later, Bluetooth in the kernel instead of `hciattach` (parked on 2026-12-27: Bluetooth is
      stable, and the kernel series comes first). Andreas Kemnade pointed to his 2018 RFC,
      [H4 devices through serdev and the device tree](https://lore.kernel.org/linux-bluetooth/20181110232034.17277-1-andreas@kemnade.info/)
      (78 lines in `hci_h4.c`, `wi2wi,w2cbw003-bluetooth`; never merged, and no serdev in
      `hci_h4.c` on master as of 2026-12-27). What ours needs on top:
      - Reset: `reset-gpios` (gpio_164), pulsed in probe.
      - Speed: the RFC uses one speed for both the start and normal operation (`speed`, 3,000,000
        by default). Ours starts at 115,200, so two speeds, and a `set_baudrate` that sends the
        CSR command (`hciattach` reads the chip's build ID first, or the switch fails). In a
        protocol struct of its own: plain H4 is shared with `hciattach`.
      - An HCI Reset after the switch, which may also cure the fault at boot.
      - The standard properties `max-speed` and `uart-has-rtscts` instead of `speed` and `flow`, a
        binding document, and a build without `CONFIG_SERIAL_DEV_BUS` (the RFC registers its
        driver unconditionally).
      - With the port claimed in the device tree, `/dev/ttyS1` and `overo-bluetooth.service` go
        away, which reviewers may see as breaking existing Overo setups.
- [ ] Last: dual-role OTG on 6.18 with the TWL4030: the ID-ground path in `omap2430` never starts a
      host session from `b_idle`, and with that patched the device's connect is still not seen.
      Compare the PHY and MUSB register setup with the working 2.6.34 kernel. The Tobi isn't
      the limit (R3564 schematic, 2026-12-27): J1 is a Mini-AB with its ID pin wired straight to the
      Overo's `USBOTG_ID`, and VBUS straight to `USBOTG_VBUS` through a ferrite bead (FB15), with no
      power switch, so the TWL4030 has to supply it. Worth measuring: C9 and C27 put 9.4 µF on
      VBUS, over the 6.5 µF that the OTG specification allows, so it rises and falls slowly.
