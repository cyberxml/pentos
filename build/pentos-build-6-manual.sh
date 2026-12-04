#!/usr/bin/env bash
# ==============================================================================
# pentos-build-6-manual.sh
# PentOS RHEL 10 Master Manual & Core Security Applications Orchestrator
#
# Changes for RHEL 10:
# - Orchestrates modernized Phase 2 core security build scripts:
#   * John the Ripper (Bleeding-Jumbo / OpenSSL 3.x)
#   * Masscan (GCC 14 C99 compatibility)
#   * Metasploit Framework (Rapid7 Omnibus + PostgreSQL 16)
#   * NetExec (Active CrackMapExec replacement via pipx)
#   * OWASP ZAP (Modern W3AF replacement + Java 21)
#   * GoWitness (Modern PhantomJS/HTTPScreenshot replacement)
#   * Software Defined Radio (GNU Radio 3.10+, RTL-SDR, HackRF, BladeRF)
# - Replaced obsolete Python 2 tools (Binwalk v2.1.1, CME, Empire v2) with
#   modern Python 3 and Golang equivalents (Gobuster, modern Binwalk, etc.)
# - Configured rockyou and standard wordlists under /usr/share/wordlists
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APPS_DIR="/opt/pentos/apps"
WORDLIST_DIR="/usr/share/wordlists"

mkdir -p "${APPS_DIR}" "${WORDLIST_DIR}"
cd "${SCRIPT_DIR}"

echo "======================================================================"
echo "==> [PentOS RHEL 10] Phase 2: Building & Deploying Core Security Tools"
echo "======================================================================"

# ------------------------------------------------------------------------------
# 1. Execute Core Phase 2 Build Scripts
# ------------------------------------------------------------------------------
echo "==> [1/7] Deploying John the Ripper (Bleeding-Jumbo)..."
if [ -x "${SCRIPT_DIR}/pentos-build-john.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-john.sh"
fi

echo "==> [2/7] Deploying Masscan (GCC 14 C99)..."
if [ -x "${SCRIPT_DIR}/pentos-build-masscan.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-masscan.sh"
fi

echo "==> [3/7] Deploying Metasploit Framework & PostgreSQL 16..."
if [ -x "${SCRIPT_DIR}/pentos-build-metasploit.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-metasploit.sh"
fi

echo "==> [4/7] Deploying NetExec (Active CrackMapExec Successor)..."
if [ -x "${SCRIPT_DIR}/pentos-build-netexec.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-netexec.sh"
fi

echo "==> [5/7] Deploying OWASP ZAP (Modern W3AF Successor)..."
if [ -x "${SCRIPT_DIR}/pentos-build-zap.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-zap.sh"
fi

echo "==> [6/7] Deploying GoWitness (Modern PhantomJS/HTTPScreenshot Successor)..."
if [ -x "${SCRIPT_DIR}/pentos-build-gowitness.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-gowitness.sh"
fi

echo "==> [7/7] Deploying Modern SDR Stack (GNU Radio 3.10+ & Drivers)..."
if [ -x "${SCRIPT_DIR}/pentos-build-sdr.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-sdr.sh"
fi

# ------------------------------------------------------------------------------
# 2. Modernize Standalone Manual Utility Applications
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Deploying Standalone Auxiliary Security Tools..."
echo "----------------------------------------------------------------------"

# A. Binwalk (Modern Python 3 / venv)
echo "==> Installing Binwalk (Python 3)..."
cd "${APPS_DIR}"
if [ ! -d "${APPS_DIR}/binwalk" ]; then
    git clone --depth 1 https://github.com/ReFirmLabs/binwalk.git "${APPS_DIR}/binwalk"
fi
cd "${APPS_DIR}/binwalk"
if [ -d "/opt/pentos/venvs/pentos-sec" ]; then
    /opt/pentos/venvs/pentos-sec/bin/pip install --upgrade .
    ln -sf /opt/pentos/venvs/pentos-sec/bin/binwalk /usr/local/bin/binwalk || true
fi

# B. Corkscrew (SSH over HTTP Tunnel)
echo "==> Compiling Corkscrew (HTTP Proxy SSH Tunnel)..."
cd "${APPS_DIR}"
if [ ! -d "${APPS_DIR}/corkscrew" ]; then
    git clone --depth 1 https://github.com/elia/corkscrew.git "${APPS_DIR}/corkscrew"
fi
cd "${APPS_DIR}/corkscrew"
if [ -f "configure" ] || autoreconf -fi 2>/dev/null; then
    ./configure --prefix=/usr/local
    make -j"$(nproc)"
    make install
else
    gcc -Wall corkscrew.c -o corkscrew
    cp -f corkscrew /usr/local/bin/
fi

# C. IcmpTunnel (TCP over ICMP)
echo "==> Compiling IcmpTunnel..."
cd "${APPS_DIR}"
if [ ! -d "${APPS_DIR}/icmptunnel" ]; then
    git clone --depth 1 https://github.com/jamesbarlow/icmptunnel.git "${APPS_DIR}/icmptunnel"
fi
cd "${APPS_DIR}/icmptunnel"
make -j"$(nproc)" || true
if [ -f icmptunnel ]; then
    cp -f icmptunnel /usr/local/bin/
fi

# D. Iodine (DNS Tunnel)
echo "==> Installing Iodine (DNS Tunneling)..."
if ! dnf -y install iodine-client iodine 2>/dev/null; then
    cd "${APPS_DIR}"
    if [ ! -d "${APPS_DIR}/iodine" ]; then
        git clone --depth 1 https://github.com/yarrick/iodine.git "${APPS_DIR}/iodine"
    fi
    cd "${APPS_DIR}/iodine"
    make -j"$(nproc)"
    make install
fi

# E. EgressBuster
echo "==> Deploying EgressBuster..."
cd "${APPS_DIR}"
if [ ! -d "${APPS_DIR}/egressbuster" ]; then
    git clone --depth 1 https://github.com/trustedsec/egressbuster.git "${APPS_DIR}/egressbuster"
fi
chmod +x "${APPS_DIR}/egressbuster/egressbuster.py" || true
ln -sf "${APPS_DIR}/egressbuster/egressbuster.py" /usr/local/bin/egressbuster || true

# F. Gobuster (Fast Go Directory & DNS Brute-Forcer)
echo "==> Installing Gobuster..."
if command -v go >/dev/null 2>&1; then
    export GOPATH="/tmp/go"
    go install github.com/OJ/gobuster/v3@latest
    cp -f "${GOPATH}/bin/gobuster" /usr/local/bin/gobuster
    rm -rf "${GOPATH}"
fi

# G. Wordlists: RockYou
echo "==> Deploying RockYou Wordlist..."
if [ ! -f "${WORDLIST_DIR}/rockyou.txt" ]; then
    if [ ! -f "${WORDLIST_DIR}/rockyou.txt.bz2" ]; then
        curl -fsSL "https://github.com/brannondorsey/naive-hashcat/releases/download/data/rockyou.txt" -o "${WORDLIST_DIR}/rockyou.txt" 2>/dev/null || \
        curl -fsSL "http://downloads.skullsecurity.org/passwords/rockyou.txt.bz2" -o "${WORDLIST_DIR}/rockyou.txt.bz2"
    fi
    if [ -f "${WORDLIST_DIR}/rockyou.txt.bz2" ]; then
        bunzip2 -f "${WORDLIST_DIR}/rockyou.txt.bz2" || true
    fi
fi

# ------------------------------------------------------------------------------
# 3. Deploy Modern Security Tool Upgrades & ISO/ISSM Approved Tools
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Deploying Modern Security Tooling Upgrades (UPGRADES.md)..."
echo "----------------------------------------------------------------------"
if [ -x "${SCRIPT_DIR}/pentos-build-upgrades.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-upgrades.sh"
fi

echo "----------------------------------------------------------------------"
echo "==> Verifying ISO/ISSM Tool Approvals Manifest & Deploying Approved Tools..."
echo "----------------------------------------------------------------------"
if [ -x "${SCRIPT_DIR}/pentos-build-approved-tools.sh" ]; then
    "${SCRIPT_DIR}/pentos-build-approved-tools.sh" "${SCRIPT_DIR}/../TOOL_APPROVALS.csv"
fi

# ------------------------------------------------------------------------------
# 4. Permissions & Verification
# ------------------------------------------------------------------------------
chgrp -hR pentester "${APPS_DIR}" "${WORDLIST_DIR}" || true
chmod -R 775 "${APPS_DIR}" || true

echo "======================================================================"
echo "==> [PentOS RHEL 10] Manual & Security Tooling Orchestration Complete"
echo "======================================================================"
