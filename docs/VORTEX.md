# QRD Vortex F5 (H55) — experimental

The QRD Vortex F5, also sold as "H55", is a Powkiddy X55 clone (RK3566) with a
rotated 720x1280 panel, 1 GB RAM and no built-in Wi-Fi. ROCKNIX boots it with
the X55 device tree plus `fbcon=rotate:1`.

The `VORTEX` variant is built differently from X35H / X35S:

| Part | VORTEX |
| --- | --- |
| Base image | dArkOS **MiniLoong** (`dArkOS_MINILOONG_trixie_11182026`): RK3566, 1 GB RAM, rotated panel, ships rotated SDL |
| U-Boot | `RK3566-Specific_uboot.bin` (the MiniLoong U-Boot doesn't light the Vortex screen) |
| Kernel / modules | Same `Image` and `modules.tar.gz` as X35H / X35S |
| DTB | `rk3566-powkiddy-x55.dtb`, built from `rk3566-powkiddy-x55.dts` in the same kernel tree (the X35H / X35S trees include it) |
| extlinux | `overlay/extlinux/VORTEX.extlinux.conf`: X55 DTB, `fbcon=rotate:1`, serial console |
| rootfs overlay | Not applied: the X35 audio path and 640x480 emulator profiles are X35-specific |

Settings are in `config.env` (`VARIANT_BASE_IMAGE`, `VARIANT_UPSTREAM_DTB`,
`VARIANT_SKIP_X35_OVERLAY`).

Build only this variant:

    sudo bash scripts/build-all.sh --variant VORTEX

or run the **Build and Release** workflow by hand with `variant` set to `VORTEX`.

## Status

The X35H image with the X55 DTB boots on a Vortex. Its boot text was upside
down with `fbcon=rotate:3` (the MiniLoong value), so this variant uses
`fbcon=rotate:1`, as ROCKNIX does. EmulationStation on the X35H image is
sideways because that image has no rotated SDL. Still to confirm on the
MiniLoong base: menu orientation (its SDL rotates 270), buttons and sticks,
audio, and sleep.
