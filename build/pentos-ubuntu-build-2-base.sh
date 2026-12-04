#!/usr/bin/env bash
# ==============================================================================
# build/pentos-ubuntu-build-2-base.sh
# PentOS Ubuntu 24.04 LTS Base Toolchain, Runtimes & Python Environment
#
# Ubuntu 24.04 Architecture:
# - Replaces DNF/RPM repository logic with APT sources (main, restricted, universe, multiverse)
# - Installs core development toolchain, compilers, network tools, and libraries
# - Configures Python 3.12+ with PEP 668 compliance (venv + pipx)
# - Installs Bats automated testing framework
# ==============================================================================

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

echo "==> [PentOS Ubuntu 24.04] Phase 2: Installing Base Toolchains, Runtimes & Libraries..."

# 1. Enable Repositories & Update Package Index
echo "==> Configuring Ubuntu repositories (main, restricted, universe, multiverse)..."
apt-get update -y
apt-get install -y --no-install-recommends \
    software-properties-common \
    ca-certificates \
    gnupg \
    lsb-release

add-apt-repository -y universe || true
add-apt-repository -y multiverse || true
add-apt-repository -y restricted || true
apt-get update -y

# 2. Core Compilers, Build Tools, and System Utilities
echo "==> Installing compilation toolchain and developer utilities..."
apt-get install -y --no-install-recommends \
    build-essential \
    gcc \
    g++ \
    make \
    cmake \
    ninja-build \
    pkg-config \
    autoconf \
    automake \
    libtool \
    git \
    curl \
    wget \
    tar \
    unzip \
    p7zip-full \
    bzip2 \
    jq \
    sudo \
    procps \
    net-tools \
    iproute2 \
    findutils \
    diffutils \
    file \
    which \
    locales

# Ensure en_US.UTF-8 locale is generated
locale-gen en_US.UTF-8 || true
update-locale LANG=en_US.UTF-8 || true

# 3. Core Network & Security Baseline Packages
echo "==> Installing network, security utilities, and hardware libraries..."
apt-get install -y --no-install-recommends \
    nmap \
    netcat-openbsd \
    socat \
    tcpdump \
    proxychains4 \
    tshark \
    wireshark-common \
    aircrack-ng \
    apparmor-utils \
    auditd \
    ufw \
    openssh-server \
    openjdk-21-jre-headless \
    libpcap-dev \
    libssl-dev \
    libffi-dev \
    libcap2-bin \
    libusb-1.0-0-dev \
    yasm \
    libgmp-dev \
    zlib1g-dev \
    libbz2-dev \
    rtl-sdr \
    librtlsdr-dev \
    hackrf \
    libhackrf-dev

# 4. Modern Python 3 Environment (PEP 668 Compliant) & Pipx
echo "==> Installing Python 3.12+ toolchain, virtual environment tools, and pipx..."
apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    python3-venv \
    python3-dev \
    pipx

export PIPX_DEFAULT_PYTHON=/usr/bin/python3
export PIPX_HOME=/opt/pentos/pipx
export PIPX_BIN_DIR=/usr/local/bin

# 5. Bats Acceptance Test Framework
if ! command -v bats >/dev/null 2>&1; then
    echo "==> Installing Bats automated acceptance testing framework..."
    rm -rf /tmp/bats
    git clone --depth 1 https://github.com/bats-core/bats-core.git /tmp/bats
    /tmp/bats/install.sh /usr/local
    rm -rf /tmp/bats
fi

# 6. PEP 668 Dedicated Python Virtual Environment
echo "==> Initializing dedicated Python virtual environment at /opt/pentos/venvs/pentos-sec..."
python3 -m venv /opt/pentos/venvs/pentos-sec
/opt/pentos/venvs/pentos-sec/bin/pip install --no-cache-dir --upgrade pip setuptools wheel
/opt/pentos/venvs/pentos-sec/bin/pip install --no-cache-dir \
    incremental \
    passlib \
    olefile \
    beautifulsoup4 \
    scrapy \
    impacket \
    cryptography \
    autopwn \
    trueseeing \
    pwntools \
    pypykatz \
    certipy-ad \
    jwt \
    pytest \
    pytest-mock

# Create pytest symlink
ln -sf /opt/pentos/venvs/pentos-sec/bin/pytest /usr/local/bin/pytest

# Environment profile drop-in
cat << 'EOF' > /etc/profile.d/pentos-python.sh
# PentOS Python & Tooling Environment Path
export PATH="/opt/pentos/bin:/usr/local/bin:${PATH}"
alias pentos-py="/opt/pentos/venvs/pentos-sec/bin/python3"
alias pentos-pip="/opt/pentos/venvs/pentos-sec/bin/pip"
EOF
chmod 0644 /etc/profile.d/pentos-python.sh

echo "==> [PentOS Ubuntu 24.04] Phase 2 base provisioning completed successfully."
