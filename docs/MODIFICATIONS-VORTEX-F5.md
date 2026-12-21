# Changes for the QRD Vortex F5

This page covers the QRD Vortex F5 (also sold as "H55"), the `VORTEX` variant. For the X35H and X35S, see [MODIFICATIONS.md](MODIFICATIONS.md).

The build starts from **llj503's [dArkOS4RK3562](https://github.com/llj503/dArkOS4RK3562)** release `20261211` (`dArkOS3562_20261211`), **not** from the dArkOS RK2023 image. Everything not listed here is llj503's image, unchanged.

The Vortex F5 is a Powkiddy X55 clone: RK3566, 1 GB RAM, a 720×1280 portrait panel mounted sideways, hall sticks, an FN (home) key and no built-in Wi-Fi. llj503's image is for RK3562 handhelds, but its AISLPC RG52Mini profile already handles the same sideways 720×1280 screen in SDL2, RetroArch and EmulationStation. So the build keeps that part and replaces what is specific to the RK3562.

This variant is **experimental**; see [Status](#status).

## Overview

| Component | File | Description |
| --- | --- | --- |
| U-Boot | `overlay/vortex/uboot/stock-emuelec-sector64.bin` | The Vortex F5's own stock U-Boot, written to sector 64 of the image |
| Kernel | `Image` | Replaces `/Image` in the boot partition. Same kernel as the X35H / X35S |
| Initrd | `overlay/vortex/boot/uInitrd` | Replaces `/uInitrd`. The dArkOS RK2023 initrd, as used with this kernel on the X35 |
| Kernel modules | `modules.tar.gz` | Installs matching `/lib/modules/<release>` into the root filesystem |
| DTB | `rk3566-qrd-vortex.dtb` | Installed **as `rk3562-rg52mini.dtb`** (see below) |
| extlinux | `extlinux.conf`, `conf.d/rg52mini.conf` | Patched in place (see below) |
| Boot logo | `vortex-bootlogo`, `uboot-display.dtb` | Fills the raw `resource` partition from `/boot/logo.bmp` (see below) |
| rootfs | `overlay/vortex/` | Sleep, stick LEDs, EmulationStation, boot logo service, boot text (see below) |
| Wi-Fi firmware | `firmware/` | Same as the X35H / X35S, for USB dongles |

The X35 rootfs overlay (X35 audio path, 640×480 emulator profiles) is not applied. Where the binaries in `overlay/vortex/` come from is recorded in `overlay/vortex/SOURCE.txt`, and the builder verifies them against `overlay/vortex/SHA256SUMS`.

## Boot partition changes

| Path | Change |
| --- | --- |
| `/Image`, `/uInitrd` | Replaced with the RK3566 kernel and initrd |
| `/rk3562-rg52mini.dtb` | Now the Vortex F5 device tree. The AISLPC RG52Mini's file name is kept because llj503's `console_detect` picks the device profile from it: 720×1280, rotation 90, hotkey on Mode (the FN key) |
| `/.console` | Set to `rg52mini`, to match |
| Other `/rk3562-*.dtb` and `extlinux/conf.d/*.conf` | **Removed**. They can't boot this kernel, so selecting one would leave the card unbootable |
| `/uboot-display.dtb` | **Added**. The stock EmuELEC device tree, which U-Boot needs to drive the panel. Linux doesn't use it |

### `APPEND` changes

`extlinux.conf` and `extlinux/conf.d/rg52mini.conf` get the same changes, because llj503's display script rewrites the first from the second.

| Item | llj503 | This mod |
| --- | --- | --- |
| Serial console | `console=ttyFIQ0,…` | `console=ttyS2,1500000n8` (the RK3566's UART) |
| Boot-time disk check | On | `fsck.mode=skip` (the initrd has no `fsck.btrfs` and printed an error on every boot) |

`fbcon=rotate:1`, which turns the text console, is kept from llj503.

## Device tree

`rk3566-qrd-vortex.dtb` differs from the Powkiddy X55 tree in these ways (source: `dts/rk3566-qrd-vortex.dts`):

| Item | Change |
| --- | --- |
| Face buttons | A/B and X/Y use the same codes as the X35H |
| FN key | On GPIO4_B1 with a pull-up, as in the stock EmuELEC tree. The X55's GPIO3_B7 is not the FN key here |
| Boot logo memory | `drm-logo` and `drm-cubic-lut` **removed**. With them the kernel tries to take over U-Boot's picture, the screen stays black and EmulationStation never starts |

The last two changes were made directly in the `.dtb` and then written into the `.dts`, which has not been compiled since. To rebuild, put the `.dts` next to `rk3566-powkiddy-x55.dts` in [AeolusUX/kernel_5_10_226](https://github.com/AeolusUX/kernel_5_10_226), build it like the X35 trees, and test it before replacing the `.dtb`.

## Boot logo

To change the logo, replace `/boot/logo.bmp` and restart. It must be an uncompressed 24- or 32-bit BMP in normal landscape, up to 1280×720; smaller pictures are centred on black.

The stock U-Boot can't read that file itself. It only reads the raw `resource` partition, so `vortex-bootlogo` turns the picture for the sideways panel and packs it there together with `uboot-display.dtb`. The build does this once, and `vortex-bootlogo.service` does it again at boot and power-off whenever the file has changed.

> **Note:** Use the stock U-Boot. Mainline U-Boot (used on the X35) has no driver for this panel, and christianhaitian's rk356x-uboot lit only the backlight.

## rootfs changes

| Path | Description |
| --- | --- |
| `/etc/systemd/sleep.conf.d/s2idle.conf` | Forces `s2idle` sleep. Without it the Vortex F5 doesn't wake |
| `/usr/local/bin/ledctl`, `ledctl.sh` | A Vortex F5 section is **added** for its stick LEDs, which are two plain GPIOs: gpio18 white, gpio134 orange, both together pink. Other devices still use llj503's code |
| `/usr/local/bin/vortex-led-breathe` | **Added**. Fades the LEDs in software for the breathing modes |
| `/usr/bin/emulationstation/emulationstation` | **Replaced** with a build of the same source plus a LED menu for the Vortex F5: White, Orange, Pink and breathing versions, no brightness |
| `/usr/local/bin/console_detect` | **Wrapped** to report `LED_TYPE=gpio`, so EmulationStation shows that menu. llj503's original is kept as `console_detect.real` |
| `/usr/local/bin/vortex-bootlogo`, `vortex-bootlogo.service` | **Added**. Keep the boot logo in step with `/boot/logo.bmp` |
| `/usr/share/plymouth/themes/text.plymouth` | Boot text set to `VORTEX_BOOT_TITLE` from `config.env` |
| `/home/ark`, `/home/ark/.config` | Owned by `ark`; the build fails if they aren't |

## Build only this variant

```sh
sudo bash scripts/build-all.sh --variant VORTEX
```

Or run the **Build and Release** workflow by hand with `variant` set to `VORTEX`. The base image and paths are set in `config.env` (`VARIANT_BASE_IMAGE`, `VARIANT_BASE_KIND`, `LLJ503_*`).

## Status

Confirmed on a Vortex F5:

- Boots from slot 1 with EmulationStation and RetroArch upright
- Sleep and wake
- Stick LEDs, including breathing, and the LED menu
- FN key
- Boot logo the right way up, installed by hand on a card

An earlier image from this build has been flashed and booted. The first image that includes the stock U-Boot, boot logo and boot text has been built, but not yet confirmed on the device.
