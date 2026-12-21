# dArkOS for PowKiddy X35H / X35S

Ready-to-flash [dArkOS](https://github.com/christianhaitian/dArkOS) images for the **PowKiddy X35H** and **X35S**, built from the official dArkOS RK2023 image.

The RK2023 image doesn't boot on the X35. This project rebuilds it with an X35-specific U-Boot, kernel and device tree, fixes speaker audio and sleep for the X35 board, and adds support for USB Wi-Fi dongles. GitHub Actions builds both variants and publishes them as GitHub Releases.

**Current base:** dArkOS `v11172026` (`dArkOS_RK2023_trixie_11192026.img`), kernel 5.10.226 from [AeolusUX/kernel_5_10_226](https://github.com/AeolusUX/kernel_5_10_226).

## Features

- Boots on the X35H (horizontal screen) and X35S (vertical screen), with a separate image for each
- Speaker audio works: the X35 needs the `SPK` playback path, not the RK2023's `HP`
- Sleep and wake work (`s2idle`, as deep sleep can't wake this board)
- USB Wi-Fi dongles: RTL8188EU/ETV, RTL8192CU, RTL8812AU and RTL8821CU, with the Debian Realtek firmware included
- Kernel log goes to the UART serial console instead of the screen
- Emulator "Restore Default" scripts use the matching 640×480 RK2023 profiles

## Install

1. Download **all** `.7z.00x` parts for your device from [Releases](../../releases): `dArkOS_X35H_*` for the X35H, `dArkOS_X35S_*` for the X35S.
2. Open the `.001` file with 7-Zip and extract the `.img`.
3. Write the `.img` to an SD card with Rufus, balenaEtcher, `dd`, etc.

## Documentation

- [What's changed from RK2023](docs/MODIFICATIONS.md): every file the build replaces or adds, and why
- [Building](docs/BUILDING.md): build the images locally, flash U-Boot by hand, update the kernel or the dArkOS base
- [GitHub Actions](docs/ACTIONS.md): how the CI builds, artifacts and releases work
- [QRD Vortex F5 (H55)](docs/VORTEX.md): experimental `VORTEX` variant for this X55 clone

## Credits and disclaimer

- **kk (AveyondFly)** created the original X35H / X35S port and image builder: [darkos_x35](https://github.com/AveyondFly/darkos_x35)
- **christianhaitian** makes dArkOS and its RK2023 base image: [dArkOS](https://github.com/christianhaitian/dArkOS)

This repository only provides image modification scripts and automation workflows. **You flash at your own risk. Back up your data first.**
