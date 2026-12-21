#!/usr/bin/env bash
# Exercise rootfs installation without downloading or mounting an SD image.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/mod-image.sh"

cd "${REPO_ROOT}"
sha256sum -c kernel-assets.sha256
check_root="$(mktemp -d)"
trap 'rm -rf -- "${check_root}"' EXIT
release="$(sed -n 's/^Kernel release: //p' "${KERNEL_BUILD_INFO}" | tr -d '\r')"

for variant in X35H X35S; do
  resolve_variant "${variant}"
  stage="${check_root}/${variant}"
  mkdir -p "${stage}/etc" "${stage}/usr/lib" "${stage}/home/ark" "${stage}/var/spool/cron/crontabs"
  # Match Debian trixie's merged /usr layout, including its /lib symlink.
  ln -s usr/lib "${stage}/lib"
  printf '@reboot spktoggle.sh\n' > "${stage}/var/spool/cron/crontabs/root"
  # The overlay step looks up ark here; use our own ids so chown works
  # without root.
  printf 'ark:x:%s:%s::/home/ark:/bin/bash\n' "$(id -u)" "$(id -g)" > "${stage}/etc/passwd"
  install_kernel_modules "${stage}"
  apply_rootfs_overlay "${stage}"
  verify_rootfs_overlay "${stage}"
  while read -r module product; do
    [[ "$(modinfo -b "${stage}" -k "${release}" -F vermagic "${module}")" == "${release} "* ]]
    modinfo -b "${stage}" -k "${release}" -F alias "${module}" |
      grep -F "usb:v0BDAp${product}" > /dev/null
    modprobe -d "${stage}" -S "${release}" --show-depends "${module}" > /dev/null
  done <<'MODULES'
8188eu 8179
8188eu 0179
rtl8192cu 8176
rtw88_8812au 8812
rtw88_8821cu C811
MODULES
  for blob in rtlwifi/rtl8192cufw.bin rtw88/rtw8812a_fw.bin rtw88/rtw8821c_fw.bin; do
    test -s "${stage}/lib/firmware/${blob}"
  done
  cmp "${KERNEL_WIFI_FIRMWARE}" "${stage}/lib/firmware/rtlwifi/rtl8188eufw.bin"
  cmp "${KERNEL_WIFI_FIRMWARE_LICENCE}" "${stage}/usr/share/licenses/rtl8188eus/LICENCE.rtlwifi-firmware.txt"
  test -s "${stage}/usr/share/doc/firmware-realtek/copyright"
  echo "Verified ${variant}: Wi-Fi module versions, USB aliases, dependencies, firmware, and rootfs overlay"
done
