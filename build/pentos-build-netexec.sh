#!/usr/bin/env bash
# ==============================================================================
# pentos-build-netexec.sh
# PentOS RHEL 10 NetExec (nxc) Deployment (Replaces CrackMapExec)
#
# Changes for RHEL 10:
# - Replaced deprecated and unmaintained CrackMapExec with NetExec (nxc)
# - Deployed via system-wide pipx in compliance with PEP 668
# - Created aliases and symlinks for both 'nxc' and 'netexec' commands
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Deploying NetExec (Active CrackMapExec Successor)..."

# Ensure pipx and build dependencies are present
dnf -y install \
    python3-pip \
    pipx \
    gcc \
    python3-devel \
    openssl-devel \
    libffi-devel

export PIPX_HOME="/opt/pentos/pipx"
export PIPX_BIN_DIR="/usr/local/bin"
mkdir -p "${PIPX_HOME}" "${PIPX_BIN_DIR}"

echo "==> Checking if NetExec is already installed..."
if command -v nxc >/dev/null 2>&1 || [ -f /usr/local/bin/nxc ]; then
    echo "==> NetExec binary is already present."
else
    echo "==> Installing NetExec via pipx..."
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force git+https://github.com/Pennyw0rth/NetExec || {
        echo "WARNING: pipx install from git failed; attempting pipx install from PyPI..."
        PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force netexec || true
    }
fi

# Ensure both 'nxc' and 'netexec' binaries exist in /usr/local/bin
if [ -f /usr/local/bin/nxc ] && [ ! -f /usr/local/bin/netexec ]; then
    ln -sf /usr/local/bin/nxc /usr/local/bin/netexec
fi

# Permissions
chgrp -hR pentester "${PIPX_HOME}" || true
chmod -R 775 "${PIPX_HOME}" || true

echo "==> [PentOS RHEL 10] NetExec verification:"
if command -v nxc >/dev/null 2>&1; then
    nxc --version || true
elif [ -f /usr/local/bin/nxc ]; then
    /usr/local/bin/nxc --version || true
fi

echo "==> [PentOS RHEL 10] NetExec installation complete."
