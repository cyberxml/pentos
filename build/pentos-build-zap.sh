#!/usr/bin/env bash
# ==============================================================================
# pentos-build-zap.sh
# PentOS RHEL 10 OWASP ZAP Deployment (Replaces Obsolete W3AF)
#
# Changes for RHEL 10:
# - Replaced dead Python 2.7 W3AF framework with modern OWASP ZAP core engine
# - Configured modern OpenJDK 21 LTS runtime
# - Deployed ZAP to /opt/pentos/apps/zap with system-wide symlink /usr/local/bin/zap
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Deploying OWASP ZAP (Replaces legacy W3AF)..."

# 1. Install Java 21 LTS Runtime
dnf -y --setopt=strict=0 install \
    java-21-openjdk \
    java-21-openjdk-headless \
    tar \
    wget \
    curl

APPS_DIR="/opt/pentos/apps"
mkdir -p "${APPS_DIR}"
cd "${APPS_DIR}"

# 2. Fetch Latest Stable OWASP ZAP Release
ZAP_TARGET_DIR="${APPS_DIR}/zap"
ZAP_TARBALL="/tmp/ZAP_Linux.tar.gz"

echo "==> Resolving latest OWASP ZAP release URL..."
# Fetch latest GitHub release tarball for Linux
ZAP_URL=$(curl -fsSL https://api.github.com/repos/zaproxy/zaproxy/releases/latest 2>/dev/null | \
    grep "browser_download_url.*ZAP_.*_Linux\.tar\.gz" | cut -d : -f 2,3 | tr -d \" | tr -d ' ' || true)

if [ -z "${ZAP_URL}" ]; then
    # Fallback to known stable release if GitHub API is rate-limited
    ZAP_URL="https://github.com/zaproxy/zaproxy/releases/download/v2.16.0/ZAP_2.16.0_Linux.tar.gz"
fi

echo "==> Downloading OWASP ZAP from ${ZAP_URL}..."
curl -fsSL "${ZAP_URL}" -o "${ZAP_TARBALL}"

echo "==> Extracting ZAP archive..."
rm -rf "${ZAP_TARGET_DIR}"
mkdir -p "${ZAP_TARGET_DIR}"
tar -xzf "${ZAP_TARBALL}" -C "${ZAP_TARGET_DIR}" --strip-components=1
rm -f "${ZAP_TARBALL}"

# 3. Binary Symlink & Permissions
chmod +x "${ZAP_TARGET_DIR}/zap.sh"
ln -sf "${ZAP_TARGET_DIR}/zap.sh" /usr/local/bin/zap
chgrp -hR pentester "${ZAP_TARGET_DIR}" || true
chmod -R 775 "${ZAP_TARGET_DIR}" || true

echo "==> [PentOS RHEL 10] OWASP ZAP deployment complete."
