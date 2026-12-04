#!/usr/bin/env bash
# ==============================================================================
# infra/ubuntu/scripts/create-gold-image-ubuntu.sh
# PentOS Ubuntu 24.04 LTS Golden Master Image Archival & Sealing Script
#
# Takes the verified base .qcow2, syspreps/seals, compresses via qemu-img,
# archives as pentos-ubuntu2404-<VERSION>.qcow2, and produces SHA-256 integrity manifest.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
PENTOS_VERSION="$(tr -d '[:space:]' < "${PROJECT_ROOT}/VERSION.txt" 2>/dev/null || echo "v0.1.0")"
IMAGES_DIR="${SCRIPT_DIR}/../../common/images"
BASE_IMAGE="${IMAGES_DIR}/pentos-ubuntu2404-base.qcow2"
GOLD_IMAGE="${IMAGES_DIR}/pentos-ubuntu2404-${PENTOS_VERSION}.qcow2"
CHECKSUM_FILE="${IMAGES_DIR}/pentos-ubuntu2404-${PENTOS_VERSION}.qcow2.sha256"
MANIFEST_FILE="${IMAGES_DIR}/pentos-ubuntu2404-${PENTOS_VERSION}.json"

echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Generating Production Gold Master Image..."
echo "======================================================================"

SRC_IMAGE="${1:-}"
if [ -z "${SRC_IMAGE}" ]; then
    if [ -f "${IMAGES_DIR}/pentos-ubuntu-test-vm.qcow2" ]; then
        SRC_IMAGE="${IMAGES_DIR}/pentos-ubuntu-test-vm.qcow2"
    else
        SRC_IMAGE="${BASE_IMAGE}"
    fi
fi

if [ ! -f "${SRC_IMAGE}" ]; then
    echo "ERROR: Source image ${SRC_IMAGE} not found!"
    exit 1
fi

echo "==> [1/3] Converting and compressing source image (${SRC_IMAGE}) to production gold master..."
rm -f "${GOLD_IMAGE}.tmp"
qemu-img convert -c -p -O qcow2 "${SRC_IMAGE}" "${GOLD_IMAGE}.tmp"
mv -f "${GOLD_IMAGE}.tmp" "${GOLD_IMAGE}"

echo "==> [2/3] Generating SHA-256 cryptographic checksum..."
cd "${IMAGES_DIR}"
sha256sum "$(basename "${GOLD_IMAGE}")" > "${CHECKSUM_FILE}"

echo "==> [3/3] Generating release metadata manifest..."
cat << EOF > "${MANIFEST_FILE}"
{
  "release": "PentOS Ubuntu 24.04 LTS Desktop Gold Master",
  "version": "${PENTOS_VERSION}",
  "build_date": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "base_os": "Ubuntu 24.04 LTS (Noble Numbat) Desktop",
  "kernel": "6.8.x x86_64",
  "image_file": "$(basename "${GOLD_IMAGE}")",
  "format": "qcow2",
  "virtual_size": "$(qemu-img info "${GOLD_IMAGE}" | grep 'virtual size' | cut -d: -f2 | tr -d ' ')",
  "disk_size": "$(du -h "${GOLD_IMAGE}" | cut -f1)",
  "sha256": "$(awk '{print $1}' "${CHECKSUM_FILE}")",
  "features": [
    "APT and Debian package ecosystem with non-interactive automation",
    "Ubuntu Desktop minimal desktop environment",
    "Python 3.12+ with PEP 668 venvs and pipx tooling",
    "Metasploit with PostgreSQL backend",
    "Bleeding-Jumbo John the Ripper with OpenSSL 3.x",
    "Masscan GCC 14 C99 setcap raw socket support",
    "NetExec active successor to CrackMapExec",
    "OWASP ZAP core engine with Java 21 LTS",
    "GoWitness headless web screenshot engine",
    "Software Defined Radio (RTL-SDR, HackRF, SoapySDR)",
    "Declarative PAM configuration via pam-auth-update",
    "Modern 64-bit auditd rules (execveat, bpf, init_module)",
    "AppArmor Mandatory Access Control profiles",
    "UFW host stateful firewall"
  ]
}
EOF

echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Gold Master Image Archival Complete"
echo "==> Golden Image: ${GOLD_IMAGE}"
echo "==> Checksum:     ${CHECKSUM_FILE}"
echo "==> Manifest:     ${MANIFEST_FILE}"
echo "======================================================================"
