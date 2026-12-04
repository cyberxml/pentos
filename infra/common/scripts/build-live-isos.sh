#!/usr/bin/env bash
# ==============================================================================
# infra/common/scripts/build-live-isos.sh
# PentOS Live Desktop & Installer Hybrid ISO Orchestrator
#
# Builds installable live hybrid USB ISOs for:
# - PentOS Ubuntu 24.04 LTS Desktop (pentos-ubuntu2404-live-<VERSION>.iso)
# - PentOS RHEL 10 / CentOS Stream 10 (pentos-centos10-live-<VERSION>.iso)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
UBUNTU_BUILDER="${PROJECT_ROOT}/infra/ubuntu/scripts/build-live-iso-ubuntu.sh"
RHEL_BUILDER="${PROJECT_ROOT}/infra/rhel/scripts/build-live-iso-rhel.sh"
IMAGES_DIR="${PROJECT_ROOT}/infra/common/images"

TARGET_UBUNTU=false
TARGET_RHEL=false

usage() {
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --ubuntu, -u    Build PentOS Ubuntu 24.04 LTS Live ISO"
    echo "  --rhel, -r      Build PentOS RHEL 10 Live ISO"
    echo "  --all, -a       Build both Ubuntu and RHEL Live ISOs (default)"
    echo "  --help, -h      Show this help message"
    echo ""
    exit 0
}

if [ $# -eq 0 ]; then
    TARGET_UBUNTU=true
    TARGET_RHEL=true
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --ubuntu|-u)
            TARGET_UBUNTU=true
            shift
            ;;
        --rhel|-r)
            TARGET_RHEL=true
            shift
            ;;
        --all|-a)
            TARGET_UBUNTU=true
            TARGET_RHEL=true
            shift
            ;;
        --help|-h)
            usage
            ;;
        *)
            echo "Unknown option: $1"
            usage
            ;;
    esac
done

echo "======================================================================"
echo "==> PentOS Live Desktop Hybrid ISO Orchestrator"
echo "======================================================================"
echo "Build Targets:"
[ "${TARGET_UBUNTU}" = true ] && echo "  - PentOS Ubuntu 24.04 LTS Live ISO"
[ "${TARGET_RHEL}" = true ] && echo "  - PentOS RHEL 10 Live ISO"
echo "======================================================================"

if [ "${TARGET_UBUNTU}" = true ]; then
    echo -e "\n==> Starting PentOS Ubuntu 24.04 Live ISO Build..."
    "${UBUNTU_BUILDER}"
fi

if [ "${TARGET_RHEL}" = true ]; then
    echo -e "\n==> Starting PentOS RHEL 10 Live ISO Build..."
    "${RHEL_BUILDER}"
fi

echo -e "\n======================================================================"
echo "==> PentOS Live Hybrid ISO Build Pipeline Completed!"
echo "======================================================================"
echo "Generated Images in ${IMAGES_DIR}:"
ls -lh "${IMAGES_DIR}"/*live*.iso 2>/dev/null || true
echo "======================================================================"
