# JioRouter AX6000 (JIDU6101) — OpenWrt 25.12-SNAPSHOT USB, Multi-WAN & Kernel 6.12.93 Hub

Complete firmware archive, ABI-matched `6.12.93` kernel modules (`vermagic: 6.12.93 SMP mod_unload aarch64`), Travelmate multi-radio failover fix, and one-click setup script for the **JioRouter AX6000 JIDU6101** (`jiorouter,ax6000-jidu6101`, MediaTek MT7986A / Filogic, `aarch64_cortex-a53`).

---

## Why This Repo Exists

The custom OpenWrt `25.12-SNAPSHOT` firmware for the **JIDU6101** runs Linux kernel **`6.12.93`** (`vermagic: 6.12.93 SMP mod_unload aarch64`, `# CONFIG_MODVERSIONS is not set`). Because `25.12-SNAPSHOT` is a rolling branch on `downloads.openwrt.org`, upstream `kmod-*` packages have moved to newer kernels (such as `6.12.118`), causing `pkg_hash` / `vermagic` mismatches if installed directly from upstream feeds.

All `.ko` modules in `kmods-6.12.93/` were compiled from upstream OpenWrt commit `3f59bc0e1410c6131bb43113952c4bc06781e95d` (`kernel: bump 6.12 to 6.12.93`) with matching `mediatek/filogic` kernel flags (`6.12.93 SMP mod_unload aarch64`).

---

## Repository Contents

| Path | Description |
|---|---|
| `firmware/` | OpenWrt `25.12-SNAPSHOT` (`6.12.93`) factory UBI, initramfs kernel, and squashfs sysupgrade images for `jiorouter_ax6000-jidu6101` |
| `kmods-6.12.93/` | 11 stripped `.ko` kernel modules verified with `vermagic: 6.12.93 SMP mod_unload aarch64` |
| `patches/travelmate-functions.sh` | Fix for Travelmate 2.4.9 `curl: (45)` stale `--interface` bug during `2.4 GHz` ↔ `5 GHz` failover |
| `install.sh` | One-click router setup script for modules, `/etc/modules.d/*`, Travelmate patch, `p910nd`, `fstab`, and `Samba4` |

### Included Kernel Modules (`kmods-6.12.93/`)

| Category | Module(s) | Purpose |
|---|---|---|
| **USB Printer** | `usblp.ko` | Raw USB printer class driver (`/dev/usb/lp0`) for `p910nd` TCP port `9100` printing |
| **FAT32 / VFAT Storage** | `fat.ko`, `vfat.ko`, `nls_cp437.ko`, `nls_iso8859-1.ko` | Read/write FAT32 USB flash drives and SD readers |
| **iOS USB Tethering** | `ipheth.ko` | Apple iPhone/iPad USB Ethernet tethering |
| **USB Serial / Microcontrollers** | `usbserial.ko`, `cdc-acm.ko`, `ch341.ko`, `cp210x.ko`, `ftdi_sio.ko` | ESP32, ESP8266, Arduino, CH340/CH341, CP2102/CP210x, FTDI USB-UART adapters |

*(Note: `tun.ko` / `/dev/net/tun`, `wireguard.ko`, `ext4`, `exfat.ko`, `ntfs3.ko`, `usbnet.ko`, `cdc_ether.ko`, `rndis_host.ko`, and `cdc_ncm.ko` are already included in the base firmware.)*

---

## Step 1: Flash OpenWrt on JIDU6101 (If Still on Stock Firmware)

> **Warning:** Always back up your stock partitions (`Factory` / `FIP` / `u-boot-env`) before flashing. Use the standard JIDU6101 OpenWrt installation procedure appropriate for your bootloader/partition layout:
- `firmware/openwrt-mediatek-filogic-jiorouter_ax6000-jidu6101-initramfs-factory.ubi` — factory UBI image
- `firmware/openwrt-mediatek-filogic-jiorouter_ax6000-jidu6101-initramfs-kernel.bin` — initramfs recovery/boot image
- `firmware/openwrt-mediatek-filogic-jiorouter_ax6000-jidu6101-squashfs-sysupgrade.bin` — persistent sysupgrade image

---

## Step 2: One-Click Installation of Modules, USB Printing & Samba4

1. Copy the release folder (excluding `firmware/`) to `/tmp/jidu6101-setup` on the router from your PC:
   ```sh
   scp -O -r kmods-6.12.93 patches install.sh root@192.168.1.1:/tmp/jidu6101-setup/
   ```
   *(If your router doesn't have `/tmp/jidu6101-setup` yet, `mkdir -p /tmp/jidu6101-setup` first, or use `tar` over `ssh`.)*
2. Run the installer on the router:
   ```sh
   ssh root@192.168.1.1 "sh /tmp/jidu6101-setup/install.sh && rm -rf /tmp/jidu6101-setup"
   ```
3. Optional user-space LuCI tools (pure user-space, **never** install upstream `kmod-*` packages):
   ```sh
   apk update
   apk add luci-app-filemanager
   /etc/init.d/rpcd restart && /etc/init.d/uhttpd restart
   ```

---

## Step 3: Travelmate Multi-Radio (`2.4 GHz` ↔ `5 GHz`) Failover Fix

### What Caused Failover Failure
In Travelmate `2.4.9-r7` (`/usr/lib/travelmate-functions.sh`), `f_conf()` cached `--interface phy0-sta0` into `trm_fetchparm` at the start of `f_main()`. When the `2.4 GHz` uplink went down and Travelmate switched to a `5 GHz` uplink (`phy1-sta0`), `f_net()` still invoked `curl --interface phy0-sta0`, triggering `curl: (45) CURLE_INTERFACE_FAILED`, which caused `trm_netcheck` to disable the secondary uplink (`enabled='0'`).

### Included Fix (`patches/travelmate-functions.sh`)
`f_net()` now resolves the live `trm_wwan` device dynamically via `ifstatus` right before running the `curl` netcheck probe.

### Recommended Wireless & Travelmate UCI Settings
Set your regulatory country code on **both** radios (e.g., `IN` for India so 5 GHz channels `36–165` work properly):
```sh
uci set wireless.radio0.country='IN'
uci set wireless.radio1.country='IN'
uci commit wireless

uci set travelmate.global.trm_enabled='1'
uci set travelmate.global.trm_proactive='1'
uci set travelmate.global.trm_netcheck='1'
uci set travelmate.global.trm_triggerdelay='2'
uci set travelmate.global.trm_maxretry='2'
uci set travelmate.global.trm_timeout='30'
uci commit travelmate

wifi reload
/etc/init.d/travelmate restart
```

---

## Step 4: Using USB Printing, Samba4 Storage & Tailscale

- **USB Network Printer (`p910nd`):**
  - Plug your USB printer into the router (use a USB hub if sharing the port with a flash drive).
  - `usblp.ko` + hotplug automatically bring up `p910nd` on **`192.168.1.1:9100`** (Raw TCP, bidirectional enabled).
  - In Windows: *Printers & scanners → Add device → Add manually → Add a printer using an IP address or hostname → TCP/IP Device → `192.168.1.1` (Port `9100`, Raw)*.
- **USB Storage & Samba4 Share:**
  - Plug in any `FAT32`, `exFAT`, `NTFS`, or `ext4` USB drive; `fstab` (`anon_mount=1`) mounts it under `/mnt/sdX1`.
  - Access from Windows File Explorer at **`\\192.168.1.1\USB`**.
- **Tailscale:**
  - Because `/dev/net/tun` is built-in/active on the router, you can install user-space `tailscale` directly:
    ```sh
    apk add --simulate tailscale   # verify zero kmod-* deps
    apk add tailscale
    /etc/init.d/tailscale enable && /etc/init.d/tailscale start
    tailscale up --accept-routes
    ```

---

## Disclaimer

Do **not** install upstream `kmod-*` packages on this `6.12.93` firmware (`opkg`/`apk` feeds target newer `6.12.x` kernels). Always keep a full MTD & config backup before making system changes.
