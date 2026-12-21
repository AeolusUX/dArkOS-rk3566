# QRD Vortex F5 (H55) — experimental

The QRD Vortex F5, also sold as "H55", is a Powkiddy X55 clone (RK3566) with a
720x1280 portrait panel, 1 GB RAM, no built-in Wi-Fi, hall sticks and an FN
(home) key. Its panel sits the same way as the Anbernic RG52 Mini's: the
console needs `fbcon=rotate:1`, and graphics are turned 90 degrees.

The `VORTEX` variant starts from **llj503's dArkOS4RK3562** release
(`dArkOS3562_20261211`, an RK3562 build for the RG52 Mini and similar) and
swaps in the RK3566 boot side used by the X35 images. llj503's own rotation
quirks (rotated SDL2, RetroArch, ES) then work unchanged.

| Part | VORTEX |
| --- | --- |
| U-Boot | The Vortex's own stock U-Boot (`overlay/vortex/uboot/stock-emuelec-sector64.bin`, sectors 64..24575 of its EmuELEC eMMC) at sector 64. It is the only one found that lights this panel for a boot logo; mainline U-Boot has no DSI driver, and Christian's rk356x-uboot sets the panel up without errors but the panel shows nothing |
| Kernel, modules, Wi-Fi firmware | Same as X35H/X35S (AeolusUX/kernel_5_10_226) |
| Initrd | `overlay/vortex/boot/uInitrd`, the dArkOS RK2023 initrd used with this kernel on X35 cards |
| DTB | `rk3566-qrd-vortex.dtb` (from `dts/rk3566-qrd-vortex.dts`), installed **as `rk3562-rg52mini.dtb`**. llj503's `console_detect` picks the device profile from that file name, and the RG52 Mini profile is what the Vortex needs: 720x1280, rotation 90, hotkey on Mode (the FN key). The RK3562 DTBs and their `conf.d` profiles are removed, since they cannot boot this kernel |
| Boot config | `extlinux.conf` **and** `extlinux/conf.d/rg52mini.conf` (llj503's display script rewrites the first from the second): serial console `ttyS2`, `fsck.mode=skip` (the initrd has no `fsck.btrfs`), `fbcon=rotate:1` kept |
| Boot logo | `/boot/logo.bmp`, a normal landscape BMP (24- or 32-bit, up to 1280x720, centred on black). The stock U-Boot only reads the raw `resource` partition, so `vortex-bootlogo` turns the picture for the sideways panel and packs it there with `/boot/uboot-display.dtb` (the stock EmuELEC tree U-Boot drives the panel from). The build fills it, and `vortex-bootlogo.service` refreshes it at boot and power-off when the file changes. The Linux tree drops the `drm-logo` handover memory: with it, the kernel never brings the screen back and ES does not start |
| Sleep | `/etc/systemd/sleep.conf.d/s2idle.conf`: without it the Vortex does not wake |
| Stick LEDs | Two plain GPIOs (gpio18 white, gpio134 orange, both pink). A Vortex branch is added to llj503's `ledctl`/`ledctl.sh` (`overlay/vortex/ledctl-vortex-block.sh`), and `vortex-led-breathe` fades them in software for the breathing modes |
| Home folder | `/home/ark` and `~/.config` are checked to belong to `ark` |

The X35 rootfs overlay (X35 audio path, 640x480 profiles) is not applied.
Settings are in `config.env` (`VARIANT_BASE_IMAGE`, `VARIANT_BASE_KIND`,
`LLJ503_*`).

EmulationStation is replaced with a build from the `3562-vortex` branch of
AeolusUX/EmulationStation-A4CMod (see `overlay/vortex/SOURCE.txt`): the same
source as llj503's binary, plus a JOYSTICK LED menu for GPIO LEDs with White,
Orange, Pink and breathing versions, and no brightness. `console_detect` is
wrapped to report `LED_TYPE=gpio` on the Vortex so ES shows that menu.

To rebuild the DTB, put `dts/rk3566-qrd-vortex.dts` next to
`rk3566-powkiddy-x55.dts` in the kernel tree (AeolusUX/kernel_5_10_226) and
build it like the X35H / X35S trees.

Build only this variant:

    sudo bash scripts/build-all.sh --variant VORTEX

or run the **Build and Release** workflow by hand with `variant` set to `VORTEX`.

## Status

Tested by hand on a Vortex, on an llj503 card converted with these same steps:

- Boots from slot 1, no fsck message, EmulationStation upright
- RetroArch upright (llj503's own build)
- Sleep and wake
- Stick LEDs, including breathing, and the trimmed JOYSTICK LED menu
- FN key (BTN_MODE on GPIO4_B1)
- Boot logo with the stock U-Boot, right way up, and changing it by replacing `/boot/logo.bmp`

The image built by these scripts has not been booted yet.
