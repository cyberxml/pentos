#!/usr/bin/env bash
# ==============================================================================
# img/download-ubuntu-24.04-iso.sh
# Downloads and verifies the upstream Ubuntu 24.04.5.1 LTS Desktop ISO
# required by Packer (ubuntu2404-pentos.pkr.hcl) and build-live-iso-ubuntu.sh.
#
# Usage:
#   ./img/download-ubuntu-24.04-iso.sh
#   ISO_URL="https://mirror.example.com/ubuntu-24.04.5.1-desktop-amd64.iso" ./img/download-ubuntu-24.04-iso.sh
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_FILE="${SCRIPT_DIR}/ubuntu-24.04.5.1-desktop-amd64.iso"
EXPECTED_SHA256="4da4a0c9035da8e68a59a838674f403f0a54472c78a83b4fb7f78d03588f85a7"

PRIMARY_URL="${ISO_URL:-https://releases.ubuntu.com/noble/ubuntu-24.04.5.1-desktop-amd64.iso}"
FALLBACK_URL="https://old-releases.ubuntu.com/releases/noble/ubuntu-24.04.5.1-desktop-amd64.iso"

if [ -f "${TARGET_FILE}" ]; then
    echo "==> Existing file found: ${TARGET_FILE}"
    echo "==> Verifying SHA-256 checksum..."
    if echo "${EXPECTED_SHA256}  ${TARGET_FILE}" | sha256sum -c -; then
        echo "==> Checksum verified. Nothing to download."
        exit 0
    fi
    echo "==> WARNING: Existing file checksum mismatch; re-downloading..."
fi

echo "==> Downloading Ubuntu 24.04.5.1 LTS Desktop ISO..."
if ! curl -fL --retry 3 --continue-at - -o "${TARGET_FILE}.part" "${PRIMARY_URL}"; then
    if [ -z "${ISO_URL:-}" ]; then
        echo "==> Primary URL failed; trying old-releases.ubuntu.com fallback..."
        curl -fL --retry 3 --continue-at - -o "${TARGET_FILE}.part" "${FALLBACK_URL}"
    else
        exit 1
    fi
fi

mv -f "${TARGET_FILE}.part" "${TARGET_FILE}"

echo "==> Verifying SHA-256 checksum..."
echo "${EXPECTED_SHA256}  ${TARGET_FILE}" | sha256sum -c -
echo "==> Ready: ${TARGET_FILE}"
