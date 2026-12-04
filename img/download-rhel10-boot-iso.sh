#!/usr/bin/env bash
# ==============================================================================
# img/download-rhel10-boot-iso.sh
# Downloads the upstream RHEL 10 / CentOS Stream 10 boot ISO required by
# Packer (centos10-pentos.pkr.hcl) and build-live-iso-rhel.sh.
#
# Note: The official Red Hat Enterprise Linux 10.3 boot ISO
# (rhel-10.3-x86_64-boot.iso, SHA-256 a7d65755139a526b3fb62c012d41b14c1f247546419e831bebb564f91451a967)
# requires a Red Hat Customer Portal download URL (pass via ISO_URL=...).
# When ISO_URL is not set, this script downloads the public CentOS Stream 10
# boot ISO from mirror.stream.centos.org as a drop-in replacement (Kickstart
# pulls all OS packages from mirror.stream.centos.org/10-stream/).
#
# Usage:
#   ./img/download-rhel10-boot-iso.sh
#   ISO_URL="https://internal-mirror.local/rhel-10.3-x86_64-boot.iso" ./img/download-rhel10-boot-iso.sh
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_FILE="${SCRIPT_DIR}/rhel-10.3-x86_64-boot.iso"
RHEL103_SHA256="a7d65755139a526b3fb62c012d41b14c1f247546419e831bebb564f91451a967"
CS10_DEFAULT_URL="https://mirror.stream.centos.org/10-stream/BaseOS/x86_64/iso/CentOS-Stream-10-latest-x86_64-boot.iso"

if [ -f "${TARGET_FILE}" ]; then
    echo "==> Existing file found: ${TARGET_FILE}"
    if echo "${RHEL103_SHA256}  ${TARGET_FILE}" | sha256sum -c - 2>/dev/null; then
        echo "==> Official RHEL 10.3 boot ISO checksum verified. Nothing to download."
        exit 0
    fi
    echo "==> Existing boot ISO present (non-RHEL-10.3 checksum, e.g., CentOS Stream 10). Keeping file."
    echo "    Remove ${TARGET_FILE} first if you want to force a fresh download."
    exit 0
fi

DOWNLOAD_URL="${ISO_URL:-${CS10_DEFAULT_URL}}"
echo "==> Downloading boot ISO from: ${DOWNLOAD_URL}"
curl -fL --retry 3 --continue-at - -o "${TARGET_FILE}.part" "${DOWNLOAD_URL}"
mv -f "${TARGET_FILE}.part" "${TARGET_FILE}"

echo "==> Downloaded: ${TARGET_FILE}"
sha256sum "${TARGET_FILE}"
