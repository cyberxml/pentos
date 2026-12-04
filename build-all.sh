#!/usr/bin/env bash
# ==============================================================================
# build-all.sh
# PentOS End-to-End Unattended Build Orchestrator (CentOS 10 & Ubuntu 24.04)
#
# Builds and verifies all PentOS deployment artifacts for the version defined
# in VERSION.txt without manual intervention:
#   1. CentOS Stream 10 QEMU Golden QCOW2 (Packer + Terraform + cs10-stig + OpenSCAP)
#   2. CentOS Stream 10 Live Hybrid ISO   (UEFI Secure Boot + Legacy BIOS + Anaconda)
#   3. CentOS Stream 10 Docker Container  (cs10-stig + Pytest/Bats verification)
#   4. Ubuntu 24.04 LTS QEMU Golden QCOW2 (Packer + Terraform + ubuntu24-stig + OpenSCAP)
#   5. Ubuntu 24.04 LTS Live Hybrid ISO   (UEFI Secure Boot + Legacy BIOS + Calamares)
#   6. Ubuntu 24.04 LTS Docker Container  (Pytest/Bats verification)
#
# Usage:
#   ./build-all.sh [OPTIONS]
#
# Options:
#   --force-bake      Force fresh Packer base QCOW2 bakes from upstream ISOs
#   --skip-bake       Reuse existing base QCOW2 images without invoking Packer
#   --no-cache        Disable Docker layer cache during container builds
#   --centos-only     Build only CentOS Stream 10 artifacts (QEMU, Live ISO, Docker)
#   --ubuntu-only     Build only Ubuntu 24.04 LTS artifacts (QEMU, Live ISO, Docker)
#   -h, --help        Show this help message
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="${SCRIPT_DIR}"
PENTOS_VERSION="$(tr -d '[:space:]' < "${PROJECT_ROOT}/VERSION.txt" 2>/dev/null || echo "v0.1.0")"
IMAGES_DIR="${PROJECT_ROOT}/infra/common/images"

PACKER_FLAGS=()
DOCKER_FLAGS=()
BUILD_CENTOS=true
BUILD_UBUNTU=true

show_help() {
    sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force-bake|-f)
            PACKER_FLAGS+=(--force-bake)
            shift
            ;;
        --skip-bake|-s)
            PACKER_FLAGS+=(--skip-bake)
            shift
            ;;
        --no-cache)
            DOCKER_FLAGS+=(--no-cache)
            shift
            ;;
        --centos-only)
            BUILD_UBUNTU=false
            shift
            ;;
        --ubuntu-only)
            BUILD_CENTOS=false
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "ERROR: Unknown option: $1" >&2
            show_help >&2
            exit 1
            ;;
    esac
done

echo "======================================================================"
echo "==> PentOS Full Build Orchestrator (Version: ${PENTOS_VERSION})"
echo "======================================================================"

# ------------------------------------------------------------------------------
# 0. Ensure STIG Submodules & Ephemeral SSH Provisioning Keypair Exist
# ------------------------------------------------------------------------------
if [ ! -f "${PROJECT_ROOT}/lockdowns/ansible/cs10-stig/tasks/main.yml" ] || \
   [ ! -f "${PROJECT_ROOT}/lockdowns/ansible/ubuntu24-stig/tasks/main.yml" ]; then
    echo "==> Initializing STIG Ansible role git submodules..."
    git -C "${PROJECT_ROOT}" submodule update --init --recursive
fi

if [ ! -f "${PROJECT_ROOT}/keys/pentos" ] || [ ! -f "${PROJECT_ROOT}/keys/pentos.pub" ]; then
    echo "==> Generating local ED25519 SSH keypair in keys/pentos (gitignored)..."
    mkdir -p "${PROJECT_ROOT}/keys"
    ssh-keygen -t ed25519 -N "" -C "pentos@local" -f "${PROJECT_ROOT}/keys/pentos"
    chmod 600 "${PROJECT_ROOT}/keys/pentos"
    chmod 644 "${PROJECT_ROOT}/keys/pentos.pub"
fi

CHECKSUMS_TO_VERIFY=()

# ------------------------------------------------------------------------------
# 1. CentOS Stream 10 (QEMU Golden QCOW2 -> Live Hybrid ISO -> Docker Container)
# ------------------------------------------------------------------------------
if [ "${BUILD_CENTOS}" = true ]; then
    echo ""
    echo "======================================================================"
    echo "==> [CentOS 10 1/3] Building STIG-hardened QEMU Golden QCOW2..."
    echo "======================================================================"
    "${PROJECT_ROOT}/infra/rhel/scripts/build-gold-pipeline-rhel.sh" "${PACKER_FLAGS[@]}"

    echo ""
    echo "======================================================================"
    echo "==> [CentOS 10 2/3] Building Live Hybrid ISO..."
    echo "======================================================================"
    "${PROJECT_ROOT}/infra/rhel/scripts/build-live-iso-rhel.sh"

    echo ""
    echo "======================================================================"
    echo "==> [CentOS 10 3/3] Building & Testing Docker Container..."
    echo "======================================================================"
    "${PROJECT_ROOT}/docker-build-rhel.sh" "${DOCKER_FLAGS[@]}"

    CHECKSUMS_TO_VERIFY+=(
        "pentos-centos10-${PENTOS_VERSION}.qcow2.sha256"
        "pentos-centos10-live-${PENTOS_VERSION}.iso.sha256"
    )
fi

# ------------------------------------------------------------------------------
# 2. Ubuntu 24.04 LTS (QEMU Golden QCOW2 -> Live Hybrid ISO -> Docker Container)
# ------------------------------------------------------------------------------
if [ "${BUILD_UBUNTU}" = true ]; then
    echo ""
    echo "======================================================================"
    echo "==> [Ubuntu 24.04 1/3] Building STIG-hardened QEMU Golden QCOW2..."
    echo "======================================================================"
    "${PROJECT_ROOT}/infra/ubuntu/scripts/build-gold-pipeline-ubuntu.sh" "${PACKER_FLAGS[@]}"

    echo ""
    echo "======================================================================"
    echo "==> [Ubuntu 24.04 2/3] Building Live Hybrid ISO..."
    echo "======================================================================"
    "${PROJECT_ROOT}/infra/ubuntu/scripts/build-live-iso-ubuntu.sh"

    echo ""
    echo "======================================================================"
    echo "==> [Ubuntu 24.04 3/3] Building & Testing Docker Container..."
    echo "======================================================================"
    "${PROJECT_ROOT}/docker-build-ubuntu.sh" "${DOCKER_FLAGS[@]}"

    CHECKSUMS_TO_VERIFY+=(
        "pentos-ubuntu2404-${PENTOS_VERSION}.qcow2.sha256"
        "pentos-ubuntu2404-live-${PENTOS_VERSION}.iso.sha256"
    )
fi

# ------------------------------------------------------------------------------
# 3. Cryptographic Integrity Verification
# ------------------------------------------------------------------------------
echo ""
echo "======================================================================"
echo "==> Verifying SHA-256 Integrity Manifests (${PENTOS_VERSION})..."
echo "======================================================================"
(cd "${IMAGES_DIR}" && sha256sum -c "${CHECKSUMS_TO_VERIFY[@]}")

echo ""
echo "======================================================================"
echo "==> PentOS ${PENTOS_VERSION} Full Build Completed Successfully!"
echo "======================================================================"
ls -lh "${IMAGES_DIR}"/pentos-*-"${PENTOS_VERSION}".* 2>/dev/null || true
docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedSince}}" | grep -E "REPOSITORY|pentos-" || true
