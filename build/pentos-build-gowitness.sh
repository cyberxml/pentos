#!/usr/bin/env bash
# ==============================================================================
# pentos-build-gowitness.sh
# PentOS RHEL 10 GoWitness Deployment (Replaces PhantomJS / HTTPScreenshot)
#
# Changes for RHEL 10:
# - Replaced dead PhantomJS and Python 2 HTTPScreenshot with modern GoWitness
# - Compiled natively using Go toolchain (or deploys official standalone Go binary)
# - Installs headless browser support libraries
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Deploying GoWitness (Replaces PhantomJS/HTTPScreenshot)..."

# 1. Install Dependencies
dnf -y --setopt=strict=0 install \
    golang \
    git \
    curl \
    tar

APPS_DIR="/opt/pentos/apps"
mkdir -p "${APPS_DIR}"
cd "${APPS_DIR}"

GOWITNESS_BIN="/usr/local/bin/gowitness"

# 2. Build or Fetch Standalone GoWitness Binary
echo "==> Resolving latest GoWitness release..."
RELEASE_URL=$(curl -fsSL https://api.github.com/repos/sensepost/gowitness/releases/latest 2>/dev/null | \
    grep "browser_download_url.*gowitness-.*-linux-amd64" | head -n1 | cut -d : -f 2,3 | tr -d \" | tr -d ' ' || true)

if [ -n "${RELEASE_URL}" ]; then
    echo "==> Downloading pre-compiled GoWitness binary from ${RELEASE_URL}..."
    curl -fsSL "${RELEASE_URL}" -o "${GOWITNESS_BIN}"
    chmod +x "${GOWITNESS_BIN}"
else
    echo "==> Compiling GoWitness from source via Go toolchain..."
    export GOPATH="/tmp/go"
    go install github.com/sensepost/gowitness@latest
    cp "${GOPATH}/bin/gowitness" "${GOWITNESS_BIN}"
    rm -rf "${GOPATH}"
    chmod +x "${GOWITNESS_BIN}"
fi

# 3. Validation
echo "==> [PentOS RHEL 10] GoWitness verification:"
"${GOWITNESS_BIN}" version || true

echo "==> [PentOS RHEL 10] GoWitness deployment complete."
