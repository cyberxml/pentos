#!/usr/bin/env bash
# ==============================================================================
# pentos-build-3-epel.sh
# PentOS RHEL 10 EPEL 10 & CRB Repository Configuration and Tool Installation
#
# Changes for RHEL 10:
# - Replaced obsolete EPEL 7 URLs and manual regex download scripts with EPEL 10 RPM
# - Enabled CodeReady Linux Builder (CRB) repository required for development headers
# - Removed dead/unsupported packages: CutyCapt (Qt4 WebKit), webkitgtk, python34-pip
# - Configured modern Python 3, pipx, and actively maintained security tool packages
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Configuring EPEL 10 and CRB Repositories..."

# 1. Enable CodeReady Linux Builder (CRB) Repository
if command -v dnf >/dev/null 2>&1; then
    echo "==> Enabling CRB (CodeReady Linux Builder) repository..."
    dnf config-manager --set-enabled crb 2>/dev/null || \
    dnf config-manager --enable crb 2>/dev/null || \
    crb enable 2>/dev/null || true
fi

# 2. Install EPEL 10 Release Package
echo "==> Installing EPEL 10 repository configuration..."
if ! rpm -q epel-release >/dev/null 2>&1; then
    dnf install -y https://dl.fedoraproject.org/pub/epel/epel-release-latest-10.noarch.rpm || \
    dnf install -y epel-release
fi

echo "==> Refreshing repository metadata..."
dnf makecache

echo "==> [PentOS RHEL 10] Installing Modern Python 3 & Pipx Environment..."
dnf -y --setopt=strict=0 install \
    python3-pip \
    pipx

echo "==> [PentOS RHEL 10] Installing File Systems & Archive Utilities..."
dnf -y --setopt=strict=0 install \
    ntfs-3g \
    p7zip \
    p7zip-plugins

echo "==> [PentOS RHEL 10] Installing Penetration Testing & Reconnaissance Tools..."
dnf -y --setopt=strict=0 install \
    clamav \
    clamd \
    nikto \
    lynis \
    rkhunter \
    hping3 \
    p0f \
    reaver \
    slowhttptest \
    hydra \
    dnsenum \
    dnstop \
    dnsmap \
    hashcat \
    radare2 || true

echo "==> [PentOS RHEL 10] Installing Forensic Utilities..."
dnf -y --setopt=strict=0 install \
    dc3dd \
    ddrescue \
    extundelete

echo "==> [PentOS RHEL 10] Installing Network Analysis & Development Libraries..."
dnf -y --setopt=strict=0 install \
    python3-scapy \
    clang \
    nodejs \
    npm

echo "==> [PentOS RHEL 10] Installing Audio & SDR Dependencies from EPEL..."
dnf -y --setopt=strict=0 install \
    portaudio \
    portaudio-devel \
    jack-audio-connection-kit \
    jack-audio-connection-kit-devel || true

echo "==> [PentOS RHEL 10] EPEL 10 and CRB installation complete."
