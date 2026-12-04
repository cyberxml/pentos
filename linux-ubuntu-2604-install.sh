#!/usr/bin/env bash
# ==============================================================================
# linux-ubuntu-2604-install.sh
#
# Automated Host Dependency Installer for PentOS CentOS 7 -> RHEL 10 Migration
# Target OS: Ubuntu 26.04 LTS (Resolute Raccoon) x86_64
#
# Installs and validates:
# - Virtualization & Hypervisor (QEMU, KVM, Libvirt, Virt-Manager, Virt-Install)
# - Cloud-init and ISO Tools (cloud-image-utils, genisoimage, xorriso)
# - Infrastructure-as-Code (HashiCorp Packer, Terraform, Packer QEMU Plugin, Ansible)
# - Container Engines (Docker, Podman)
# - Build Toolchains & Compilers (GCC, G++, Make, CMake, Ninja, Autotools, Libtool)
# - Languages & Runtimes (Python 3, Pip, Pipx, Go, Rust, Cargo)
# - Packaging Tools (RPM, RPM2CPIO, Createrepo_c)
# ==============================================================================

set -euo pipefail

# Text formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Determine privilege wrapper and real target user
if [ "${EUID}" -eq 0 ]; then
    SUDO=""
    TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo "root")}"
else
    SUDO="sudo"
    TARGET_USER="$(whoami)"
fi

TARGET_HOME=$(getent passwd "${TARGET_USER}" | cut -d: -f6)

echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} PentOS Migration: Ubuntu 26.04 Host Dependency Installer             ${NC}"
echo -e "${BLUE}${BOLD} Target User: ${TARGET_USER} (Home: ${TARGET_HOME})                    ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

# ------------------------------------------------------------------------------
# 1. Host OS Compatibility Check
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/7] Checking OS Compatibility & Hardware Virtualization...${NC}"
if [ -f /etc/os-release ]; then
    . /etc/os-release
    if [ "${ID}" != "ubuntu" ]; then
        echo -e "${YELLOW}Warning: Target OS is ${PRETTY_NAME}, expected Ubuntu 26.04.${NC}"
    else
        echo -e "${GREEN}Detected host: ${PRETTY_NAME}${NC}"
    fi
fi

# Check hardware virtualization flags
if grep -q -E '(vmx|svm)' /proc/cpuinfo; then
    echo -e "${GREEN}Hardware virtualization flags (VMX/SVM) detected.${NC}"
else
    echo -e "${RED}ERROR: Hardware virtualization (VT-x/AMD-V) is disabled in BIOS/UEFI or unavailable.${NC}"
    exit 1
fi

# ------------------------------------------------------------------------------
# 2. Base System Updates & Core Utilities
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[2/7] Updating APT package repositories and base utilities...${NC}"
export DEBIAN_FRONTEND=noninteractive

${SUDO} apt-get update -y
${SUDO} apt-get install -y --no-install-recommends \
    apt-transport-https \
    ca-certificates \
    curl \
    wget \
    gnupg \
    lsb-release \
    software-properties-common \
    git \
    tar \
    gzip \
    bzip2 \
    xz-utils \
    unzip \
    jq

# ------------------------------------------------------------------------------
# 3. Compilers, Build Systems, and Languages
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/7] Installing compilers, build tools, and language runtimes...${NC}"
${SUDO} apt-get install -y \
    build-essential \
    gcc \
    g++ \
    make \
    cmake \
    ninja-build \
    autoconf \
    automake \
    libtool \
    libtool-bin \
    pkg-config \
    python3 \
    python3-pip \
    python3-venv \
    pipx \
    golang-go \
    rustc \
    cargo

# Ensure pipx environment path is registered for target user
if [ "${TARGET_USER}" != "root" ]; then
    ${SUDO} -u "${TARGET_USER}" pipx ensurepath || true
else
    pipx ensurepath || true
fi

# ------------------------------------------------------------------------------
# 4. Virtualization, Libvirt, and ISO Utilities
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[4/7] Installing QEMU, KVM, Libvirt, and disk utilities...${NC}"
${SUDO} apt-get install -y \
    qemu-system-x86 \
    qemu-utils \
    libvirt-daemon-system \
    libvirt-clients \
    bridge-utils \
    virtinst \
    virt-manager \
    cloud-image-utils \
    genisoimage \
    xorriso \
    libosinfo-bin \
    seabios \
    cpu-checker

# Ensure QEMU BIOS ROMs are linked from seabios
if [ -d /usr/share/seabios ] && [ -d /usr/share/qemu ]; then
    ${SUDO} ln -sf /usr/share/seabios/*.bin /usr/share/qemu/ 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# 5. Container Engines & Packaging Tools
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[5/7] Installing Container engines and RPM packaging tools...${NC}"
${SUDO} apt-get install -y \
    docker.io \
    docker-compose-v2 \
    podman \
    rpm \
    rpm2cpio \
    createrepo-c

# ------------------------------------------------------------------------------
# 6. HashiCorp Packer, Terraform & Ansible
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[6/7] Configuring HashiCorp APT Repository and installing Packer, Terraform & Ansible...${NC}"
KEYRING_PATH="/usr/share/keyrings/hashicorp-archive-keyring.gpg"
REPO_LIST="/etc/apt/sources.list.d/hashicorp.list"

if [ ! -f "${KEYRING_PATH}" ]; then
    wget -O- https://apt.releases.hashicorp.com/gpg | \
        ${SUDO} gpg --dearmor -o "${KEYRING_PATH}"
fi

UBUNTU_CODENAME="$(lsb_release -cs)"
echo "deb [signed-by=${KEYRING_PATH}] https://apt.releases.hashicorp.com ${UBUNTU_CODENAME} main" | \
    ${SUDO} tee "${REPO_LIST}" > /dev/null

${SUDO} apt-get update -y
${SUDO} apt-get install -y packer terraform ansible

# Install Packer QEMU Plugin for the target user
echo "Installing Packer QEMU plugin for user ${TARGET_USER}..."
if [ "${TARGET_USER}" != "root" ]; then
    ${SUDO} -u "${TARGET_USER}" packer plugins install github.com/hashicorp/qemu || true
else
    packer plugins install github.com/hashicorp/qemu || true
fi

# Install required Ansible Galaxy collections for STIG lockdowns
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ANSIBLE_REQS="${SCRIPT_DIR}/lockdowns/ansible/UBUNTU24-STIG/collections/requirements.yml"
echo "Installing Ansible Galaxy collections (community.general, ansible.posix) for user ${TARGET_USER}..."
if [ -f "${ANSIBLE_REQS}" ]; then
    if [ "${TARGET_USER}" != "root" ]; then
        ${SUDO} -u "${TARGET_USER}" ansible-galaxy collection install -r "${ANSIBLE_REQS}" || true
    else
        ansible-galaxy collection install -r "${ANSIBLE_REQS}" || true
    fi
else
    if [ "${TARGET_USER}" != "root" ]; then
        ${SUDO} -u "${TARGET_USER}" ansible-galaxy collection install community.general ansible.posix || true
    else
        ansible-galaxy collection install community.general ansible.posix || true
    fi
fi

# ------------------------------------------------------------------------------
# 7. Services & User Group Configuration
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[7/7] Configuring services and user group memberships...${NC}"

# Enable and start Libvirt daemon
${SUDO} systemctl enable libvirtd
${SUDO} systemctl start libvirtd

# Ensure libvirt default network is active & autostarted
if ${SUDO} virsh net-info default >/dev/null 2>&1; then
    ${SUDO} virsh net-autostart default || true
    if [ "$(${SUDO} virsh net-info default | awk '/Active:/ {print $2}')" != "yes" ]; then
        ${SUDO} virsh net-start default || true
    fi
fi

# Add target user to kvm, libvirt, and docker groups
if [ "${TARGET_USER}" != "root" ]; then
    for grp in kvm libvirt docker; do
        if getent group "${grp}" >/dev/null 2>&1; then
            ${SUDO} usermod -aG "${grp}" "${TARGET_USER}"
            echo -e "${GREEN}Added user '${TARGET_USER}' to group '${grp}'.${NC}"
        fi
    done
fi

# ------------------------------------------------------------------------------
# Final Verification Health Check
# ------------------------------------------------------------------------------
echo -e "\n${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} Verification Health Check Summary                                   ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

test_tool() {
    local cmd="$1"
    local label="$2"
    if command -v "${cmd}" >/dev/null 2>&1; then
        printf "  ${GREEN}[ PASS ]${NC} %-24s : %s\n" "${label}" "$(command -v "${cmd}")"
    else
        printf "  ${RED}[ FAIL ]${NC} %-24s : ${RED}Not found${NC}\n" "${label}"
    fi
}

test_tool "qemu-system-x86_64" "QEMU x86_64"
test_tool "virsh"              "Libvirt CLI"
test_tool "virt-install"       "Virt-Install"
test_tool "cloud-localds"      "Cloud-Localds"
test_tool "genisoimage"        "GenISOImage"
test_tool "xorriso"            "Xorriso"
test_tool "packer"             "HashiCorp Packer"
test_tool "terraform"          "HashiCorp Terraform"
test_tool "ansible-playbook"   "Ansible"
test_tool "ansible-galaxy"     "Ansible Galaxy"
test_tool "docker"             "Docker Engine"
test_tool "podman"             "Podman Engine"
test_tool "gcc"                "GCC Compiler"
test_tool "g++"                "G++ Compiler"
test_tool "make"               "Make"
test_tool "cmake"              "CMake"
test_tool "ninja"              "Ninja"
test_tool "libtool"            "Libtool"
test_tool "python3"            "Python 3"
test_tool "pipx"               "Pipx"
test_tool "go"                 "Go Compiler"
test_tool "rustc"              "Rust Compiler"
test_tool "rpm"                "RPM"
test_tool "createrepo_c"       "Createrepo_c"

echo ""
if [ -w /dev/kvm ]; then
    echo -e "  ${GREEN}[ PASS ]${NC} /dev/kvm is writable by ${TARGET_USER}"
else
    echo -e "  ${YELLOW}[ WARN ]${NC} /dev/kvm permissions may require logging out and back in to apply group changes."
fi

if systemctl is-active --quiet libvirtd; then
    echo -e "  ${GREEN}[ PASS ]${NC} libvirtd service is active"
else
    echo -e "  ${RED}[ FAIL ]${NC} libvirtd service is not active"
fi

echo -e "\n${GREEN}${BOLD}Host installation routine completed successfully!${NC}"
echo -e "Note: If group memberships were modified, run 'newgrp libvirt' or log out and back in."
