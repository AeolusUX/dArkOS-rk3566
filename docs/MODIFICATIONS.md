# Changes from the dArkOS RK2023 image

This page covers the X35H and X35S. The Vortex F5 starts from a different image, llj503's dArkOS4RK3562; see [MODIFICATIONS-VORTEX-F5.md](MODIFICATIONS-VORTEX-F5.md).

The build starts from the official dArkOS RK2023 image and changes the files below. Everything else is stock dArkOS.

The X35H and X35S have identical hardware and differ only in screen orientation, so the build produces two separate images.

## Overview

| Component | File | Description |
| --- | --- | --- |
| U-Boot | `RK3566-Specific_uboot.bin` | Written to sector 64 of the image (same as `flash-uboot.sh`) |
| Kernel | `Image` | Replaces `/Image` in the boot partition |
| Kernel modules | `modules.tar.gz` | Installs matching `/lib/modules/<release>` into the root filesystem |
| DTB | `rk3566-powkiddy-x35h.dtb` / `rk3566-powkiddy-x35s.dtb` | Copied to the root of the boot partition |
| extlinux | `overlay/extlinux/*.extlinux.conf` | Entire file replaced; three changes to `APPEND` compared with upstream (see below) |
| rootfs | `overlay/rootfs/` | s2idle, device identification, audio, and emulator restore scripts (see below) |
| Wi-Fi firmware | `firmware/` | Debian `firmware-realtek` package and RTL8188EU firmware, installed into the root filesystem (sources in `firmware/SOURCE.txt`) |

Kernel provenance (commit, kernel release, enabled Wi-Fi drivers, toolchain) is recorded in `kernel-build-info.txt`, and `kernel-assets.sha256` holds the checksums the builder verifies.

## extlinux.conf `APPEND` changes

| Item | Upstream RK2023 | This mod |
| --- | --- | --- |
| LCD console | `console=tty1` | **Removed** |
| Kernel log level | `loglevel=5` | **Removed** |
| Serial console | None | `console=ttyS2,1500000n8` (logs go through UART instead of occupying the LCD) |

`FDT` is also changed to the corresponding X35H / X35S DTB. Templates are in `overlay/extlinux/`; `scripts/mod-image.sh` replaces `extlinux/extlinux.conf` on the boot partition with the matching one.

## rootfs changes

| Path | Description |
| --- | --- |
| `/etc/systemd/sleep.conf.d/s2idle.conf` | Forces `MemorySleepMode=s2idle` and `SuspendState=mem` (deep sleep cannot wake up on this board) |
| `/home/ark/.config/.DEVICE` | Set to `X35H` / `X35S` (written according to the build variant; no longer uses the upstream `RK2023`) |
| `/usr/local/bin/spktoggle.sh` | X35 mute restoration / speaker path uses **SPK** (RK2023/RGB30 continue using the historical HP logic) |
| root crontab | **Removes** `@reboot spktoggle.sh` (if the device is already using SPK at boot, this would switch it to HP → resulting in no speaker audio) |
| `/usr/local/bin/Fix Audio.sh` | Detects X35H/X35S and sets **SPK** when fixing audio |
| `/opt/system/Advanced/Fix Audio.sh` | Same as above |
| `/usr/local/bin/headphone-audio-switch.sh` | Prioritizes reading `HEADPHONE=` from extcon, falling back to dmesg |
| `Restore Default {Drastic,GZdoom,LZdoom,PPSSPP}*.sh` | X35 uses the RK2023 configuration profiles (also 640×480) |

Templates are in `overlay/rootfs/`. During the build they are copied into the mounted rootfs partition (p4, btrfs); `.DEVICE` is overridden by `mod-image.sh` according to the variant.

> **Note:** Upstream writes the RK2023/RGB30 "speaker" as `Playback Path=HP`. On the X35, HP disables `spk-ctl`, resulting in no speaker audio. **SPK must be used instead.**
