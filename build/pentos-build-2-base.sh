#!/usr/bin/env bash
# ==============================================================================
# pentos-build-2-base.sh
# PentOS RHEL 10 Base System & Core Toolchain Installation
#
# Changes for RHEL 10:
# - Migrated package manager from yum to dnf (DNF5)
# - Removed obsolete packages: xulrunner, comedilib, comedilib-devel, agg,
#   wireshark-gnome, rsh, tokyocabinet, urlview, php-xmlrpc
# - Replaced legacy Python 2 packages with Python 3 equivalents
# - Installed modern equivalents: wireshark-qt, wireshark-cli (tshark),
#   gcc-c++, cmake, libssh-devel
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Stopping packagekit if active..."
systemctl stop packagekit.service 2>/dev/null || true

echo "==> [PentOS RHEL 10] Updating base system repositories..."
dnf -y update

echo "==> [PentOS RHEL 10] Installing Development Tools & Compilers..."
dnf -y --setopt=strict=0 install \
    @development-tools \
    gcc \
    gcc-c++ \
    make \
    cmake \
    ninja-build \
    autoconf \
    automake \
    libtool \
    pkgconf-pkg-config \
    swig \
    rpmdevtools \
    golang \
    cargo \
    rust \
    ruby \
    ruby-devel \
    rubygems \
    opencl-headers

echo "==> [PentOS RHEL 10] Installing Core Security & Audit Utilities..."
dnf -y --setopt=strict=0 install \
    aide \
    net-snmp \
    net-snmp-utils \
    nmap \
    openldap-clients \
    openscap \
    openscap-utils \
    scap-workbench \
    openssh-askpass \
    proxychains-ng \
    rfkill \
    podman \
    podman-compose \
    jq \
    unzip

echo "==> [PentOS RHEL 10] Installing Modern Wireshark Stack..."
# wireshark-qt and wireshark-cli (tshark) replace obsolete wireshark-gnome
dnf -y --setopt=strict=0 install \
    wireshark \
    wireshark-cli \
    wireshark-qt

echo "==> [PentOS RHEL 10] Installing Network & System Administration Tools..."
dnf -y --setopt=strict=0 install \
    ftp \
    tftp \
    lynx \
    telnet \
    whois \
    mutt \
    irssi \
    graphviz \
    gimp \
    fltk \
    libsmi \
    libssh-devel

echo "==> [PentOS RHEL 10] Installing Database Runtimes & Client Libraries..."
dnf -y --setopt=strict=0 install \
    mariadb \
    mariadb-devel \
    mariadb-server \
    postgresql-server

echo "==> [PentOS RHEL 10] Installing Python 3 Stack (Migrated from Python 2)..."
dnf -y --setopt=strict=0 install \
    python3 \
    python3-devel \
    python3-pip \
    python3-matplotlib \
    python3-pillow \
    python3-tornado \
    python3-scipy \
    python3-tkinter \
    python3-m2crypto

echo "==> [PentOS RHEL 10] Installing Perl Modules..."
dnf -y --setopt=strict=0 install \
    perl-Authen-SASL \
    perl-Convert-ASN1 \
    perl-Digest-HMAC \
    perl-LDAP \
    perl-XML-SAX-Writer

echo "==> [PentOS RHEL 10] Installing PHP Stack..."
dnf -y --setopt=strict=0 install \
    php-dba \
    php-ldap \
    php-mysqlnd \
    php-odbc \
    php-pgsql \
    php-snmp \
    php-soap

echo "==> [PentOS RHEL 10] Installing TeX Live & Remote Access Utilities..."
dnf -y --setopt=strict=0 install \
    texlive-base \
    texlive-dvipng \
    texlive-kpathsea \
    tigervnc

echo "==> [PentOS RHEL 10] Installing Hardware & SDR Driver Foundations..."
dnf -y --setopt=strict=0 install \
    libgusb \
    libgusb-devel \
    fftw \
    fftw-devel \
    orc \
    orc-devel \
    qt5-qtbase-devel

echo "==> [PentOS RHEL 10] Base system installation complete."
