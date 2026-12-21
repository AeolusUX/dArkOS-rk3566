#!/usr/bin/env bash
# Patch one dArkOS image copy for X35H, X35S or VORTEX (uboot, boot, rootfs).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=config.env
source "${REPO_ROOT}/config.env"

part_path() {
  local disk="$1" part="$2"

  if [[ "${disk}" == /dev/loop* ]]; then
    echo "${disk}p${part}"
    return 0
  fi

  if [[ -b "${disk}p${part}" ]]; then
    echo "${disk}p${part}"
  elif [[ -b "${disk}${part}" ]]; then
    echo "${disk}${part}"
  else
    echo "${disk}p${part}"
  fi
}

wait_for_block() {
  local dev="$1" disk="${2:-}"
  local i

  for ((i = 1; i <= 50; i++)); do
    [[ -b "${dev}" ]] && return 0
    [[ -n "${disk}" ]] && partprobe "${disk}" 2>/dev/null || true
    udevadm settle 2>/dev/null || true
    sleep 0.2
  done

  echo "Error: block device not ready: ${dev}" >&2
  return 1
}

setup_loop_image() {
  local image="$1"
  local loop_dev

  loop_dev="$(losetup -Pf --show "${image}")"
  partprobe "${loop_dev}" 2>/dev/null || true
  udevadm settle 2>/dev/null || true
  echo "${loop_dev}"
}

usage() {
  cat <<EOF
Usage: $(basename "$0") <variant> <input.img> <output.img>

  variant   X35H, X35S or VORTEX (must match MOD_VARIANTS in config.env)
  input     Base raw image: dArkOS RK2023, or llj503 dArkOS4RK3562 for VORTEX
  output    Modified image path (should differ from input)

Environment:
  SKIP_UBOOT=1     Skip U-Boot flash (for testing kernel/dtb only)
EOF
}

require_root() {
  [[ "$(id -u)" -eq 0 ]] || {
    echo "Error: run as root (sudo) for loop mount / dd." >&2
    exit 1
  }
}

resolve_variant() {
  local want="$1"
  want="${want^^}"
  local entry name dtb
  for entry in "${MOD_VARIANTS[@]}"; do
    IFS=':' read -r name dtb <<< "${entry}"
    if [[ "${name}" == "${want}" ]]; then
      VARIANT_NAME="${name}"
      VARIANT_DTB="${dtb}"
      VARIANT_UPSTREAM="${VARIANT_UPSTREAM_DTB[${name}]-${UPSTREAM_DTB}}"
      VARIANT_X35_OVERLAY=1
      VARIANT_DEVICE="${VARIANT_DEVICE_ID[${name}]:-${name}}"
      VARIANT_SDL="${VARIANT_ROTATED_SDL[${name}]:-}"
      VARIANT_KIND="${VARIANT_BASE_KIND[${name}]:-darkos}"
      [[ "${VARIANT_SKIP_X35_OVERLAY[${name}]:-0}" == "1" ]] && VARIANT_X35_OVERLAY=0
      return 0
    fi
  done
  echo "Error: unknown variant '${want}'. Valid: $(variants_list)" >&2
  exit 1
}

variants_list() {
  local entry name dtb out=""
  for entry in "${MOD_VARIANTS[@]}"; do
    IFS=':' read -r name dtb <<< "${entry}"
    out+="${name} "
  done
  echo "${out}"
}

patch_extlinux() {
  local conf="$1"
  local template="${REPO_ROOT}/overlay/extlinux/${VARIANT_NAME}.extlinux.conf"

  [[ -f "${template}" ]] || {
    echo "Error: missing extlinux template: ${template}" >&2
    exit 1
  }

  cp -f "${template}" "${conf}"
}

verify_extlinux() {
  local conf="$1"

  if grep -qE '(^|[[:space:]])console=tty1([[:space:]]|$)' "${conf}"; then
    echo "Error: extlinux.conf still contains console=tty1" >&2
    exit 1
  fi
  if grep -qE '(^|[[:space:]])loglevel=' "${conf}"; then
    echo "Error: extlinux.conf still contains loglevel=" >&2
    exit 1
  fi
  if ! grep -q 'console=ttyS2,1500000n8' "${conf}"; then
    echo "Error: extlinux.conf missing console=ttyS2,1500000n8" >&2
    exit 1
  fi
}

mount_rootfs() {
  local dev="$1" mnt="$2"
  local fstype

  fstype="$(blkid -p -o value -s TYPE "${dev}" 2>/dev/null || true)"
  case "${fstype}" in
    btrfs)
      mount -t btrfs -o subvol=/ "${dev}" "${mnt}"
      ;;
    ext4)
      mount "${dev}" "${mnt}"
      ;;
    "")
      echo "Error: could not detect filesystem on ${dev}" >&2
      exit 1
      ;;
    *)
      echo "Error: unsupported rootfs type '${fstype}' on ${dev}" >&2
      exit 1
      ;;
  esac
}

install_kernel_modules() {
  local root_mnt="$1"
  local archive="${REPO_ROOT}/${KERNEL_MODULES_ARCHIVE}"
  local build_info="${REPO_ROOT}/${KERNEL_BUILD_INFO}"
  local firmware_package="${REPO_ROOT}/${REALTEK_FIRMWARE_PACKAGE}"
  local release driver

  release="$(sed -n 's/^Kernel release: //p' "${build_info}" | tr -d '\r')"
  [[ "${release}" =~ ^[A-Za-z0-9._+-]+$ ]] || {
    echo "Error: invalid kernel release in ${build_info}" >&2
    exit 1
  }

  # Install the modules built with Image, rather than relying on modules from
  # the upstream RK2023 kernel. Existing releases remain available for rollback.
  echo "[mod] installing matching kernel modules for ${release}"
  tar -xzf "${archive}" --no-same-owner -C "${root_mnt}"
  [[ -f "${root_mnt}/lib/modules/${release}/modules.dep" ]] || {
    echo "Error: module archive does not contain ${release}/modules.dep" >&2
    exit 1
  }
  for driver in rockchip_wlan/rtl8188eu/8188eu.ko \
      realtek/rtlwifi/rtl8192cu/rtl8192cu.ko \
      realtek/rtw88/rtw88_8812au.ko realtek/rtw88/rtw88_8821cu.ko; do
    [[ -s "${root_mnt}/lib/modules/${release}/kernel/drivers/net/wireless/${driver}" ]] || {
      echo "Error: required Wi-Fi module ${driver} is missing from ${release}" >&2
      exit 1
    }
  done
  depmod -b "${root_mnt}" "${release}"

  if [[ "$(dpkg-deb -f "${firmware_package}" Package)" != firmware-realtek ||
        "$(dpkg-deb -f "${firmware_package}" Version)" != "${REALTEK_FIRMWARE_VERSION}" ||
        "$(dpkg-deb -f "${firmware_package}" Architecture)" != all ]]; then
    echo "Error: unexpected firmware package metadata in ${firmware_package}" >&2
    exit 1
  fi
  echo "[mod] extracting Debian Realtek firmware ${REALTEK_FIRMWARE_VERSION}"
  dpkg-deb --extract "${firmware_package}" "${root_mnt}"
  install -D -m 0644 "${REPO_ROOT}/${KERNEL_WIFI_FIRMWARE}" \
    "${root_mnt}/lib/firmware/rtlwifi/rtl8188eufw.bin"
  install -D -m 0644 "${REPO_ROOT}/${KERNEL_WIFI_FIRMWARE_LICENCE}" \
    "${root_mnt}/usr/share/licenses/rtl8188eus/LICENCE.rtlwifi-firmware.txt"
  install -D -m 0644 "${REPO_ROOT}/firmware/SOURCE.txt" \
    "${root_mnt}/usr/share/doc/rtl8188eus/SOURCE.txt"
  mkdir -p "${root_mnt}/usr/share/darkos"
  cp -f "${build_info}" "${root_mnt}/usr/share/darkos/kernel-build-info.txt"
}

apply_rootfs_overlay() {
  local root_mnt="$1"
  local overlay="${REPO_ROOT}/overlay/rootfs"
  local device_file="${root_mnt}/home/ark/.config/.DEVICE"
  local cron_file="${root_mnt}/var/spool/cron/crontabs/root"
  local ark_uid ark_gid

  [[ -d "${overlay}" ]] || return 0

  echo "[mod] applying rootfs overlay from overlay/rootfs/"
  # Do not keep the checkout owner (uid 1001 on GitHub runners): that left
  # /home/ark and /home/ark/.config owned by 1001, so ark could not write
  # there (no ~/.ssh, no ~/.config/KILLIT, so the Select+Start exit failed).
  cp -a --no-preserve=ownership "${overlay}/." "${root_mnt}/"
  ark_uid="$(awk -F: '$1=="ark"{print $3}' "${root_mnt}/etc/passwd")"
  ark_gid="$(awk -F: '$1=="ark"{print $4}' "${root_mnt}/etc/passwd")"
  [[ -n "${ark_uid}" && -n "${ark_gid}" ]] || {
    echo "Error: no ark user in ${root_mnt}/etc/passwd" >&2
    exit 1
  }
  if [[ -d "${overlay}/home/ark" ]]; then
    chown "${ark_uid}:${ark_gid}" "${root_mnt}/home/ark"
    (cd "${overlay}/home/ark" && find . -mindepth 1 -print0) \
      | (cd "${root_mnt}/home/ark" && xargs -0 -r chown -h "${ark_uid}:${ark_gid}")
  fi

  # Variant-specific device id (overlay ships X35H as placeholder)
  mkdir -p "$(dirname "${device_file}")"
  printf '%s\n' "${VARIANT_DEVICE}" > "${device_file}"
  chown "${ark_uid}:${ark_gid}" "${device_file}"
  echo "[mod] set .DEVICE=${VARIANT_DEVICE}"

  # Upstream @reboot spktoggle.sh toggles SPK→HP when path is already SPK.
  # On X35 that mutes the speaker amp; headphone-audio-switch.sh is enough at boot.
  if [[ -f "${cron_file}" ]]; then
    if grep -q 'spktoggle\.sh' "${cron_file}"; then
      echo "[mod] removing @reboot spktoggle.sh from root crontab"
      sed -i '/spktoggle\.sh/d' "${cron_file}"
    fi
  else
    echo "[mod] warning: root crontab not found at ${cron_file}" >&2
  fi
}

verify_rootfs_overlay() {
  local root_mnt="$1"
  local sleep_conf="${root_mnt}/etc/systemd/sleep.conf.d/s2idle.conf"
  local device_file="${root_mnt}/home/ark/.config/.DEVICE"
  local fix_audio="${root_mnt}/usr/local/bin/Fix Audio.sh"
  local spktoggle="${root_mnt}/usr/local/bin/spktoggle.sh"
  local cron_file="${root_mnt}/var/spool/cron/crontabs/root"
  local device_id
  local ark_uid path

  ark_uid="$(awk -F: '$1=="ark"{print $3}' "${root_mnt}/etc/passwd")"
  for path in "${root_mnt}/home/ark" "${root_mnt}/home/ark/.config"; do
    [[ "$(stat -c %u "${path}")" == "${ark_uid}" ]] || {
      echo "Error: ${path#${root_mnt}} is not owned by ark (uid ${ark_uid})" >&2
      exit 1
    }
  done

  [[ -f "${sleep_conf}" ]] || {
    echo "Error: missing ${sleep_conf}" >&2
    exit 1
  }
  grep -q '^MemorySleepMode=s2idle$' "${sleep_conf}" || {
    echo "Error: s2idle.conf missing MemorySleepMode=s2idle" >&2
    exit 1
  }
  grep -q '^SuspendState=mem$' "${sleep_conf}" || {
    echo "Error: s2idle.conf missing SuspendState=mem" >&2
    exit 1
  }

  [[ -f "${device_file}" ]] || {
    echo "Error: missing ${device_file}" >&2
    exit 1
  }
  device_id="$(tr -d '\r\n' < "${device_file}")"
  [[ "${device_id}" == "${VARIANT_DEVICE}" ]] || {
    echo "Error: .DEVICE is '${device_id}', expected '${VARIANT_DEVICE}'" >&2
    exit 1
  }

  [[ -f "${fix_audio}" ]] || {
    echo "Error: missing ${fix_audio}" >&2
    exit 1
  }
  grep -q 'X35H' "${fix_audio}" || {
    echo "Error: Fix Audio.sh missing X35H support" >&2
    exit 1
  }

  [[ -f "${spktoggle}" ]] || {
    echo "Error: missing ${spktoggle}" >&2
    exit 1
  }
  grep -q 'X35H' "${spktoggle}" || {
    echo "Error: spktoggle.sh missing X35H support" >&2
    exit 1
  }
  grep -q 'unmute_path="SPK"' "${spktoggle}" || {
    echo "Error: spktoggle.sh missing X35 unmute_path=SPK" >&2
    exit 1
  }

  if [[ -f "${cron_file}" ]] && grep -q 'spktoggle\.sh' "${cron_file}"; then
    echo "Error: root crontab still contains spktoggle.sh @reboot" >&2
    exit 1
  fi
}

# Replace the base image SDL2 with a rotated build (VARIANT_ROTATED_SDL).
# The rotated files must be the same SDL version as the base image.
install_rotated_sdl() {
  local root_mnt="$1"
  local src="${REPO_ROOT}/${VARIANT_SDL}"
  local lib="libSDL2-2.0.so.0.3200.10"
  local arch dir

  (cd "${src}" && sha256sum -c --quiet SHA256SUMS) || {
    echo "Error: checksum mismatch in ${VARIANT_SDL}" >&2
    exit 1
  }
  for arch in aarch64 armhf; do
    case "${arch}" in
      aarch64) dir="${root_mnt}/usr/lib/aarch64-linux-gnu" ;;
      armhf) dir="${root_mnt}/usr/lib/arm-linux-gnueabihf" ;;
    esac
    [[ -f "${dir}/${lib}" ]] || {
      echo "Error: base image has no ${dir#${root_mnt}}/${lib} to replace" >&2
      exit 1
    }
    echo "[mod] installing rotated SDL2 (${arch})"
    install -m 0644 "${src}/${lib}.${arch}" "${dir}/${lib}"
    cmp -s "${src}/${lib}.${arch}" "${dir}/${lib}" || {
      echo "Error: rotated SDL2 (${arch}) did not install" >&2
      exit 1
    }
  done
}

# ---- VORTEX on llj503's dArkOS4RK3562 (VARIANT_BASE_KIND=llj503) ----------
# Everything here was tried by hand on a Vortex F5 first (docs/MODIFICATIONS-VORTEX-F5.md).
LLJ_ASSETS="${REPO_ROOT}/overlay/vortex"

llj_patch_boot_conf() {
  local conf="$1"
  # Serial console of the RK3566 (the RK3562 one is ttyFIQ0), and no initrd
  # fsck: the X35 initrd has no fsck.btrfs and prints an error on every boot.
  sed -i -E \
    -e 's/console=ttyFIQ0,[0-9]+/console=ttyS2,1500000n8/' \
    -e '/APPEND/{/fsck\.mode=skip/!s/ rootwait/ fsck.mode=skip rootwait/}' \
    -e "s|^([[:space:]]*FDT[[:space:]]+).*|\\1/${LLJ503_PROFILE_DTB}|" \
    "${conf}"
  grep -q 'console=ttyS2,1500000n8' "${conf}" &&
    grep -q 'fsck.mode=skip' "${conf}" &&
    grep -q 'fbcon=rotate:1' "${conf}" &&
    grep -qE "FDT[[:space:]]+/${LLJ503_PROFILE_DTB}" "${conf}" || {
      echo "Error: ${conf#${boot_mnt}/} was not patched as expected" >&2
      exit 1
    }
}

llj_mod_boot() {
  local boot_mnt="$1" dtb_path="$2"
  local f

  (cd "${LLJ_ASSETS}" && sha256sum -c --quiet SHA256SUMS) || {
    echo "Error: checksum mismatch in overlay/vortex" >&2
    exit 1
  }
  for f in extlinux/extlinux.conf "${LLJ503_PROFILE_CONF}" Image uInitrd; do
    [[ -f "${boot_mnt}/${f}" ]] || {
      echo "Error: base image boot partition has no ${f}; is it llj503's dArkOS4RK3562?" >&2
      exit 1
    }
  done

  echo "[mod] replacing kernel Image and uInitrd (RK3566 X35 kernel)"
  cp -f "${REPO_ROOT}/${KERNEL_IMAGE}" "${boot_mnt}/Image"
  cp -f "${LLJ_ASSETS}/boot/uInitrd" "${boot_mnt}/uInitrd"

  # Only the Vortex F5 tree stays: the RK3562 trees would not boot this kernel,
  # so picking one in dtbselector would leave the card unbootable.
  echo "[mod] removing RK3562 device trees and their boot profiles"
  find "${boot_mnt}" -maxdepth 1 -name 'rk3562-*.dtb' -delete
  find "${boot_mnt}/extlinux/conf.d" -maxdepth 1 -name '*.conf' \
    ! -name "$(basename "${LLJ503_PROFILE_CONF}")" -delete

  echo "[mod] installing ${VARIANT_DTB} as ${LLJ503_PROFILE_DTB}"
  cp -f "${dtb_path}" "${boot_mnt}/${LLJ503_PROFILE_DTB}"
  printf '%s\n' "${LLJ503_PROFILE_DTB%.dtb}" | sed 's/^rk3562-//' > "${boot_mnt}/.console"

  # The stock U-Boot drives the panel from its own (stock EmuELEC) tree,
  # which vortex-bootlogo packs into the resource partition with the logo.
  echo "[mod] installing uboot-display.dtb for the boot logo"
  cp -f "${LLJ_ASSETS}/boot/uboot-display.dtb" "${boot_mnt}/uboot-display.dtb"
  [[ -f "${boot_mnt}/logo.bmp" ]] || {
    echo "Error: base image boot partition has no logo.bmp" >&2
    exit 1
  }

  # llj503's display-mode rewrites extlinux.conf from conf.d, so patch both.
  for f in extlinux/extlinux.conf "${LLJ503_PROFILE_CONF}"; do
    echo "[mod] patching ${f}"
    llj_patch_boot_conf "${boot_mnt}/${f}"
  done
}

# Boot logo: the stock U-Boot reads it from the raw resource partition.
# Fill it now so the first boot shows it too; vortex-bootlogo.service keeps
# it in step with /boot/logo.bmp afterwards.
llj_write_bootlogo() {
  local boot_mnt="$1" resource_dev="$2" img
  img="$(mktemp)"
  echo "[mod] writing the boot logo to ${resource_dev}"
  python3 "${LLJ_ASSETS}/rootfs/usr/local/bin/vortex-bootlogo" \
    --boot "${boot_mnt}" --dry-run "${img}"
  [[ -s "${img}" && "$(head -c4 "${img}")" == "RSCE" ]] || {
    echo "Error: vortex-bootlogo made no resource image" >&2
    rm -f "${img}"
    exit 1
  }
  dd if=/dev/zero of="${resource_dev}" bs=1M status=none 2>/dev/null || true
  dd if="${img}" of="${resource_dev}" bs=512 conv=fsync,notrunc status=none
  rm -f "${img}"
}

# Vortex F5 boot splash text (the same edit as BrandingChanger.sh, at build time).
set_boot_title() {
  local root_mnt="$1"
  local theme="${root_mnt}/usr/share/plymouth/themes/text.plymouth"
  local title="${VORTEX_BOOT_TITLE:-}"
  [[ -n "${title}" ]] || return 0
  [[ -f "${theme}" ]] || {
    echo "[mod] warning: no text.plymouth in the base image, boot title left alone" >&2
    return 0
  }
  echo "[mod] setting the boot title to: ${title}"
  sed -i "/^title=/c\\title=${title}" "${theme}"
  grep -qxF "title=${title}" "${theme}" || {
    echo "Error: could not set the boot title in ${theme#${root_mnt}}" >&2
    exit 1
  }
}

llj_mod_rootfs() {
  local root_mnt="$1"
  local ark_uid ark_gid f line

  ark_uid="$(awk -F: '$1=="ark"{print $3}' "${root_mnt}/etc/passwd")"
  ark_gid="$(awk -F: '$1=="ark"{print $4}' "${root_mnt}/etc/passwd")"
  [[ -n "${ark_uid}" && -n "${ark_gid}" ]] || {
    echo "Error: no ark user in ${root_mnt}/etc/passwd" >&2
    exit 1
  }

  # Our kernel does not wake from deep sleep.
  echo "[mod] installing s2idle sleep setting"
  install -D -m 0644 "${REPO_ROOT}/overlay/rootfs/etc/systemd/sleep.conf.d/s2idle.conf" \
    "${root_mnt}/etc/systemd/sleep.conf.d/s2idle.conf"

  # Stick LEDs: two plain GPIOs instead of llj503's UART LED controller.
  echo "[mod] adding the Vortex F5 GPIO LED branch to ledctl"
  install -m 0755 "${LLJ_ASSETS}/rootfs/usr/local/bin/vortex-led-breathe" \
    "${root_mnt}/usr/local/bin/vortex-led-breathe"
  for f in "${root_mnt}/usr/local/bin/ledctl" "${root_mnt}/usr/local/bin/ledctl.sh"; do
    [[ -f "${f}" ]] || continue
    grep -q 'QRD Vortex F5: stick LEDs' "${f}" && continue
    line="$(grep -n -m1 -E '^(# =+ 控制方式检测|LED_DEV=)' "${f}" | cut -d: -f1)"
    [[ -n "${line}" ]] || {
      echo "Error: no place to add the Vortex F5 LED branch in ${f#${root_mnt}}" >&2
      exit 1
    }
    sed -i "$((line - 1))r ${LLJ_ASSETS}/ledctl-vortex-block.sh" "${f}"
    bash -n "${f}" || {
      echo "Error: ${f#${root_mnt}} does not parse after the LED patch" >&2
      exit 1
    }
  done
  [[ -f "${root_mnt}/usr/local/bin/ledctl" ]] || echo "[mod] warning: base image has no ledctl" >&2

  # EmulationStation with a GPIO LED menu (White/Orange/Pink, no brightness),
  # and console_detect reporting LED_TYPE=gpio on the Vortex F5 so ES shows it.
  local es="${root_mnt}/usr/bin/emulationstation/emulationstation"
  local cd="${root_mnt}/usr/local/bin/console_detect"
  [[ -f "${es}" && -f "${cd}" ]] || {
    echo "Error: base image has no EmulationStation or console_detect" >&2
    exit 1
  }
  echo "[mod] installing EmulationStation with the Vortex F5 LED menu"
  install -m 0755 "${LLJ_ASSETS}/rootfs/usr/bin/emulationstation/emulationstation" "${es}"
  if ! grep -q 'QRD Vortex F5' "${cd}"; then
    mv "${cd}" "${cd}.real"
    install -m 0755 "${LLJ_ASSETS}/rootfs/usr/local/bin/console_detect" "${cd}"
  fi

  echo "[mod] installing vortex-bootlogo and its service"
  install -m 0755 "${LLJ_ASSETS}/rootfs/usr/local/bin/vortex-bootlogo" \
    "${root_mnt}/usr/local/bin/vortex-bootlogo"
  install -m 0644 "${LLJ_ASSETS}/rootfs/etc/systemd/system/vortex-bootlogo.service" \
    "${root_mnt}/etc/systemd/system/vortex-bootlogo.service"
  mkdir -p "${root_mnt}/etc/systemd/system/multi-user.target.wants"
  ln -sf /etc/systemd/system/vortex-bootlogo.service \
    "${root_mnt}/etc/systemd/system/multi-user.target.wants/vortex-bootlogo.service"

  # ark must own its home and ~/.config (the uid 1001 problem on X35 images).
  chown "${ark_uid}:${ark_gid}" "${root_mnt}/home/ark" "${root_mnt}/home/ark/.config"
  for f in "${root_mnt}/home/ark" "${root_mnt}/home/ark/.config"; do
    [[ "$(stat -c %u "${f}")" == "${ark_uid}" ]] || {
      echo "Error: ${f#${root_mnt}} is not owned by ark" >&2
      exit 1
    }
  done
}

main() {
  local variant="${1:-}"
  local input="${2:-}"
  local output="${3:-}"

  [[ -n "${variant}" && -n "${input}" && -n "${output}" ]] || {
    usage >&2
    exit 1
  }

  resolve_variant "${variant}"

  [[ -f "${input}" ]] || {
    echo "Error: input image not found: ${input}" >&2
    exit 1
  }

  local uboot_path="${REPO_ROOT}/${UBOOT_BIN}"
  local kernel_path="${REPO_ROOT}/${KERNEL_IMAGE}"
  local dtb_path="${REPO_ROOT}/${VARIANT_DTB}"
  local modules_path="${REPO_ROOT}/${KERNEL_MODULES_ARCHIVE}"
  local build_info_path="${REPO_ROOT}/${KERNEL_BUILD_INFO}"
  local firmware_path="${REPO_ROOT}/${KERNEL_WIFI_FIRMWARE}"
  local firmware_licence_path="${REPO_ROOT}/${KERNEL_WIFI_FIRMWARE_LICENCE}"

  for f in "${uboot_path}" "${kernel_path}" "${dtb_path}" "${modules_path}" \
      "${build_info_path}" "${firmware_path}" "${firmware_licence_path}" \
      "${REPO_ROOT}/${REALTEK_FIRMWARE_PACKAGE}"; do
    [[ -f "${f}" ]] || {
      echo "Error: missing mod asset: ${f}" >&2
      exit 1
    }
  done

  echo "[mod] verifying kernel asset checksums"
  (cd "${REPO_ROOT}" && sha256sum -c kernel-assets.sha256)

  require_root

  echo "[mod] variant=${VARIANT_NAME} dtb=${VARIANT_DTB}"
  echo "[mod] ${input} -> ${output}"

  mkdir -p "$(dirname "${output}")"
  cp --reflink=auto "${input}" "${output}" 2>/dev/null || cp "${input}" "${output}"

  if [[ "${SKIP_UBOOT:-0}" == "1" ]]; then
    echo "[mod] SKIP_UBOOT=1, skipping U-Boot flash"
  elif [[ "${VARIANT_KIND}" == "llj503" ]]; then
    # The Vortex F5's own stock U-Boot (idbloader + uboot partition, sectors
    # 64..24575 of its eMMC): the only one here that lights its panel.
    echo "[mod] writing the Vortex F5 stock U-Boot @ sector 64"
    dd if="${LLJ_ASSETS}/uboot/stock-emuelec-sector64.bin" of="${output}" \
      bs=512 seek=64 conv=notrunc status=none
  else
    echo "[mod] flashing U-Boot"
    "${REPO_ROOT}/flash-uboot.sh" --no-backup -p "${BOOT_PART}" "${output}"
  fi

  local loop_dev disk boot_mnt="" root_mnt=""
  loop_dev="$(setup_loop_image "${output}")"
  disk="${loop_dev}"

  local boot_dev root_dev
  boot_dev="$(part_path "${disk}" "${BOOT_PART}")"
  root_dev="$(part_path "${disk}" "${ROOTFS_PART}")"
  wait_for_block "${boot_dev}" "${disk}" || exit 1
  wait_for_block "${root_dev}" "${disk}" || exit 1

  cleanup() {
    umount "${boot_mnt}" 2>/dev/null || true
    umount "${root_mnt}" 2>/dev/null || true
    [[ -n "${boot_mnt}" ]] && rmdir "${boot_mnt}" 2>/dev/null || true
    [[ -n "${root_mnt}" ]] && rmdir "${root_mnt}" 2>/dev/null || true
    [[ -n "${loop_dev}" ]] && losetup -d "${loop_dev}" 2>/dev/null || true
  }
  trap cleanup EXIT

  boot_mnt="$(mktemp -d)"
  root_mnt="$(mktemp -d)"
  mount "${boot_dev}" "${boot_mnt}"
  mount_rootfs "${root_dev}" "${root_mnt}"

  if [[ "${VARIANT_KIND}" == "llj503" ]]; then
    llj_mod_boot "${boot_mnt}" "${dtb_path}"
    llj_write_bootlogo "${boot_mnt}" "$(part_path "${disk}" 2)"
    install_kernel_modules "${root_mnt}"
    llj_mod_rootfs "${root_mnt}"
    set_boot_title "${root_mnt}"
  else
  local extlinux_dir="${boot_mnt}/extlinux"
  local extlinux_conf="${extlinux_dir}/extlinux.conf"
  [[ -f "${extlinux_conf}" ]] || {
    echo "Error: missing ${extlinux_conf}" >&2
    exit 1
  }

  cp -a "${extlinux_conf}" "${extlinux_conf}.bak"

  echo "[mod] replacing kernel Image"
  cp -f "${kernel_path}" "${boot_mnt}/Image"

  echo "[mod] installing ${VARIANT_DTB}"
  cp -f "${dtb_path}" "${boot_mnt}/${VARIANT_DTB}"

  echo "[mod] installing extlinux.conf (from overlay/extlinux/${VARIANT_NAME}.extlinux.conf)"
  patch_extlinux "${extlinux_conf}"
  verify_extlinux "${extlinux_conf}"

  if [[ -n "${VARIANT_UPSTREAM}" && -f "${boot_mnt}/${VARIANT_UPSTREAM}" ]]; then
    echo "[mod] removing upstream ${VARIANT_UPSTREAM}"
    rm -f "${boot_mnt}/${VARIANT_UPSTREAM}"
  fi

  install_kernel_modules "${root_mnt}"
  if [[ "${VARIANT_X35_OVERLAY}" == "1" ]]; then
    apply_rootfs_overlay "${root_mnt}"
    verify_rootfs_overlay "${root_mnt}"
  else
    echo "[mod] ${VARIANT_NAME}: keeping the base image rootfs (no X35 overlay)"
  fi
  if [[ -n "${VARIANT_SDL}" ]]; then
    install_rotated_sdl "${root_mnt}"
  fi
  fi

  sync
  umount "${boot_mnt}"
  umount "${root_mnt}"
  rmdir "${boot_mnt}"
  rmdir "${root_mnt}"
  boot_mnt=""
  root_mnt=""
  losetup -d "${loop_dev}"
  loop_dev=""
  trap - EXIT

  sync
  echo "[mod] done: ${output}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
