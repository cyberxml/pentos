#!/usr/bin/env bash
# ==============================================================================
# pentos-build-masscan.sh
# PentOS RHEL 10 Masscan Compilation & Deployment
#
# Changes for RHEL 10:
# - Replaced legacy 1.0.4 tarball with upstream Git release
# - Built under GCC 14/15 using explicit C99 standards (-std=gnu99)
# - Suppressed strict implicit function declaration errors
# - Granted raw socket network capabilities (cap_net_raw) for non-root execution
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Building Masscan..."

# 1. Install Build Dependencies
dnf -y --setopt=strict=0 install \
    gcc \
    make \
    libpcap-devel \
    libcap \
    git

APPS_DIR="/opt/pentos/apps"
mkdir -p "${APPS_DIR}"
cd "${APPS_DIR}"

# 2. Fetch Latest Masscan Source
MASSCAN_DIR="${APPS_DIR}/masscan"
if [ ! -d "${MASSCAN_DIR}" ]; then
    echo "==> Cloning Masscan repository..."
    git clone --depth 1 https://github.com/robertdavidgraham/masscan.git "${MASSCAN_DIR}"
else
    echo "==> Updating existing Masscan source tree..."
    cd "${MASSCAN_DIR}"
    git pull || true
fi

# 3. Compile under GCC 14/15 with C99 Flags
cd "${MASSCAN_DIR}"
echo "==> Compiling Masscan with GCC 14/15 C99 compatibility flags..."
make clean || true
make CC=gcc CFLAGS="-g -O3 -Wall -std=gnu99 -Wno-error=implicit-function-declaration -Wno-error=implicit-int" -j"$(nproc)"

echo "==> Installing Masscan..."
make install

# 4. Capabilities & Permissions
if command -v setcap >/dev/null 2>&1; then
    MASSCAN_BIN=$(command -v masscan || echo "/usr/bin/masscan")
    if [ -f "${MASSCAN_BIN}" ]; then
        echo "==> Granting cap_net_raw capability to ${MASSCAN_BIN}..."
        setcap cap_net_raw=eip "${MASSCAN_BIN}" || true
    fi
fi

echo "==> [PentOS RHEL 10] Masscan compilation and installation complete."
