#!/usr/bin/env bash
# Download and extract an upstream dArkOS base image.
# Usage: download-base.sh [image-basename]   (default: BASE_IMAGE_BASENAME)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=config.env
source "${REPO_ROOT}/config.env"

IMAGE_BASENAME="${1:-${BASE_IMAGE_BASENAME}}"

CACHE_DIR="${REPO_ROOT}/.cache"
mkdir -p "${CACHE_DIR}"

BASE_IMG="${CACHE_DIR}/${IMAGE_BASENAME}.img"
ARCHIVE_PREFIX="${CACHE_DIR}/${IMAGE_BASENAME}.img.7z"

if [[ -f "${BASE_IMG}" ]]; then
  echo "[download] Base image already present: ${BASE_IMG}"
  exit 0
fi

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Error: required command not found: $1" >&2
    exit 1
  }
}

need_cmd curl
need_cmd 7z

# llj503 dArkOS4RK3562 (VORTEX base): <basename>.img.xz split into 7z volumes,
# with a sha256 of the .img.xz. Unpacked sparse, and the archives are deleted
# as soon as they are used, to stay inside the CI runner's disk.
if [[ "${IMAGE_BASENAME}" == dArkOS3562_* ]]; then
  need_cmd xz
  XZ_FILE="${CACHE_DIR}/${IMAGE_BASENAME}.img.xz"
  XZ_PREFIX="${XZ_FILE}.7z"
  curl -fL --retry 5 --retry-delay 10 -o "${XZ_FILE}.sha256" \
    "${LLJ503_DOWNLOAD_BASE}/${IMAGE_BASENAME}.img.xz.sha256"
  part=1
  while true; do
    part_file="${XZ_PREFIX}.$(printf '%03d' "${part}")"
    url="${LLJ503_DOWNLOAD_BASE}/${IMAGE_BASENAME}.img.xz.7z.$(printf '%03d' "${part}")"
    if [[ ! -f "${part_file}" ]]; then
      echo "[download] Fetching ${url}"
      if ! curl -fL --retry 5 --retry-delay 10 -C - -o "${part_file}" "${url}"; then
        if [[ "${part}" -eq 1 ]]; then
          echo "Error: failed to download first archive part" >&2
          exit 1
        fi
        rm -f "${part_file}"
        break
      fi
    fi
    part=$((part + 1))
  done
  echo "[extract] ${XZ_PREFIX}.001 -> ${XZ_FILE}"
  7z x -y "-o${CACHE_DIR}" "${XZ_PREFIX}.001"
  rm -f "${XZ_PREFIX}".*
  echo "[verify] ${XZ_FILE}"
  want="$(awk '{print $1; exit}' "${XZ_FILE}.sha256")"
  have="$(sha256sum "${XZ_FILE}" | awk '{print $1}')"
  [[ -n "${want}" && "${want}" == "${have}" ]] || {
    echo "Error: sha256 mismatch for ${XZ_FILE} (want ${want}, have ${have})" >&2
    exit 1
  }
  echo "[extract] ${XZ_FILE} -> ${BASE_IMG}"
  xz -dc "${XZ_FILE}" | dd of="${BASE_IMG}" bs=4M conv=sparse status=none
  rm -f "${XZ_FILE}"
  echo "[download] Ready: ${BASE_IMG}"
  exit 0
fi

part=1
while true; do
  part_file="${ARCHIVE_PREFIX}.$(printf '%03d' "${part}")"
  url="${DARKOS_DOWNLOAD_BASE}/${IMAGE_BASENAME}.img.7z.$(printf '%03d' "${part}")"
  if [[ -f "${part_file}" ]]; then
    echo "[download] Skip existing part: ${part_file}"
  else
    echo "[download] Fetching ${url}"
    if ! curl -fL --retry 5 --retry-delay 10 -C - -o "${part_file}" "${url}"; then
      if [[ "${part}" -eq 1 ]]; then
        echo "Error: failed to download first archive part" >&2
        exit 1
      fi
      rm -f "${part_file}"
      break
    fi
  fi
  part=$((part + 1))
done

first_part="${ARCHIVE_PREFIX}.001"
[[ -f "${first_part}" ]] || {
  echo "Error: missing ${first_part}" >&2
  exit 1
}

echo "[extract] ${first_part} -> ${BASE_IMG}"
7z x -y "-o${CACHE_DIR}" "${first_part}"

[[ -f "${BASE_IMG}" ]] || {
  echo "Error: extraction did not produce ${BASE_IMG}" >&2
  exit 1
}

echo "[download] Ready: ${BASE_IMG}"
