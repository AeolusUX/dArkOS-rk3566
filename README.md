# dArkOS for PowKiddy X35H / X35S and QRD Vortex F5

Ready-to-flash [dArkOS](https://github.com/christianhaitian/dArkOS) images for the **PowKiddy X35H** and **X35S**, and an experimental one for the **QRD Vortex F5** (also sold as "H55").

The two device families start from different base images:

| Device | Image | Base image |
| --- | --- | --- |
| PowKiddy X35H / X35S | `dArkOS_X35H_*` / `dArkOS_X35S_*` | christianhaitian's dArkOS for the RK2023, `v11172026` (`dArkOS_RK2023_trixie_11192026.img`) |
| QRD Vortex F5 (H55) | `dArkOS_VORTEX_*` | llj503's [dArkOS4RK3562](https://github.com/llj503/dArkOS4RK3562), `20261211` (`dArkOS3562_20261211`). **Not** the RK2023 image |

All of them use kernel 5.10.226 from [AeolusUX/kernel_5_10_226](https://github.com/AeolusUX/kernel_5_10_226). GitHub Actions builds every variant and publishes them as GitHub Releases.

**X35H / X35S:** the RK2023 image doesn't boot on the X35, so the build swaps in an X35-specific U-Boot, kernel and device tree, fixes speaker audio and sleep, and adds support for USB Wi-Fi dongles.

**Vortex F5:** llj503's image is made for RK3562 handhelds such as the AISLPC RG52Mini, whose sideways 720x1280 screen matches the Vortex F5's. The build keeps its screen rotation, RetroArch and EmulationStation setup, and swaps in the RK3566 kernel, a Vortex F5 device tree and the Vortex F5's own stock U-Boot.

## X35H / X35S features

- Boots on the X35H (horizontal screen) and X35S (vertical screen), with a separate image for each
- Speaker audio works: the X35 needs the `SPK` playback path, not the RK2023's `HP`
- Sleep and wake work (`s2idle`, as deep sleep can't wake this board)
- USB Wi-Fi dongles: RTL8188EU/ETV, RTL8192CU, RTL8812AU and RTL8821CU, with the Debian Realtek firmware included
- Kernel log goes to the UART serial console instead of the screen
- Emulator "Restore Default" scripts use the matching 640×480 RK2023 profiles

## Vortex F5 features (experimental)

- Boot logo: replace `/boot/logo.bmp` (uncompressed 24- or 32-bit BMP, up to 1280×720) and it shows on the next boot
- FN key works as the hotkey
- Stick LEDs in white, orange or pink, with breathing, set from the EmulationStation menu
- Sleep and wake work (`s2idle`)
- Same USB Wi-Fi modules and firmware as the X35 images

Details are in [MODIFICATIONS-VORTEX-F5.md](docs/MODIFICATIONS-VORTEX-F5.md).

## Install

1. Download **all** `.7z.00x` parts for your device from [Releases](../../releases): `dArkOS_X35H_*` for the X35H, `dArkOS_X35S_*` for the X35S, `dArkOS_VORTEX_*` for the Vortex F5.
2. Open the `.001` file with 7-Zip and extract the `.img`.
3. Write the `.img` to an SD card with Rufus, balenaEtcher, `dd`, etc.

## Documentation

- [What's changed from RK2023](docs/MODIFICATIONS.md) (X35H / X35S): every file the build replaces or adds, and why
- [What's changed for the Vortex F5](docs/MODIFICATIONS-VORTEX-F5.md): the same list for the `VORTEX` variant, which starts from llj503's image
- [Building](docs/BUILDING.md): build the images locally, flash U-Boot by hand, update the kernel or the base image
- [GitHub Actions](docs/ACTIONS.md): how the CI builds, artifacts and releases work

## Credits and disclaimer

- **kk (AveyondFly)** created the original X35H / X35S port and image builder: [darkos_x35](https://github.com/AveyondFly/darkos_x35)
- **christianhaitian** makes dArkOS and the RK2023 base image used for the X35H / X35S: [dArkOS](https://github.com/christianhaitian/dArkOS)
- **llj503** makes the RK3562 build of dArkOS used as the Vortex F5's base image: [dArkOS4RK3562](https://github.com/llj503/dArkOS4RK3562)

This repository only provides image modification scripts and automation workflows. **You flash at your own risk. Back up your data first.**
