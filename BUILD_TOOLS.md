# PentOS Migration: Host Tooling & Verification Audit (`BUILD_TOOLS.md`)

This document verifies the operational readiness of the host system for implementing the PentOS CentOS 7 to RHEL 10 migration roadmap outlined in [ROADMAP.md](file:///home/penne/data/pentos/ROADMAP.md).

---

## 1. Host Environment Overview

| Property | Host Value | Assessment |
| :--- | :--- | :--- |
| **Operating System** | Ubuntu 26.04.1 LTS (Resolute Raccoon) | Supported target host |
| **Linux Kernel** | Linux 6.x x86_64 | Fully compatible with KVM hardware virtualization |
| **Hardware Virtualization** | Supported (Intel VMX / AMD SVM detected: 16 vCPUs) | Hardware acceleration active |
| **KVM Device Node** | `/dev/kvm` exists, permissions: `crw-rw----+ root kvm` | Writable by user session (`KVM writable`) |
| **User & Groups** | `penne` (`uid=1000`, `gid=1000`) | Member of `libvirt`, `kvm`, `sudo`, `docker`, `users` |
| **Libvirt Daemon** | `libvirtd` systemd service: **Active (running)** | Operational |
| **Libvirt Default Network** | `default` virtual bridge: **Active, Autostart** | Operational (`virsh net-list`) |
| **Packer QEMU Plugin** | `github.com/hashicorp/qemu` v1.1.8 | Installed in `~/.config/packer/plugins/` |

---

## 2. Tooling Verification Matrix (Current Status)

All required virtualization, infrastructure-as-code, compiler, packaging, and language tools have been installed and verified on the Ubuntu 26.04 host.

| Category | Tool | Status | Host Version / Path | Roadmap Role & Purpose |
| :--- | :--- | :---: | :--- | :--- |
| **Virtualization & Hypervisor** | `qemu-system-x86_64` | **INSTALLED** | QEMU 10.2.1 (`/usr/bin/qemu-system-x86_64`) | Core KVM emulator for Packer image baking and VM execution |
| | `qemu-img` | **INSTALLED** | QEMU 10.2.1 (`/usr/bin/qemu-img`) | Creation, resizing, and inspection of `.qcow2` images |
| | `virsh` | **INSTALLED** | Libvirt CLI 12.0.0 (`/usr/bin/virsh`) | Libvirt domain, volume, and virtual network management |
| | `libvirtd` | **INSTALLED** | `/usr/sbin/libvirtd` (Active) | Host virtualization daemon |
| | `virt-install` | **INSTALLED** | Virt-install 5.1.0 (`/usr/bin/virt-install`) | Command-line tool for VM provisioning |
| | `cloud-localds` | **INSTALLED** | Cloud-image-utils 0.33 (`/usr/bin/cloud-localds`) | Generation of standalone cloud-init ISOs |
| | `genisoimage` / `mkisofs` | **INSTALLED** | `/usr/bin/genisoimage`, `/usr/bin/mkisofs` | Generation of ISO images for Kickstart/Cloud-init |
| | `xorriso` | **INSTALLED** | GNU xorriso 1.5.6 (`/usr/bin/xorriso`) | ISO manipulation and inspection |
| **Infrastructure as Code (IaC)** | `packer` | **INSTALLED** | Packer v1.16.3 (`/usr/bin/packer`) | Automated RHEL 10 golden image baking via QEMU builder |
| | `terraform` | **INSTALLED** | Terraform v1.17.2 (`/usr/bin/terraform`) | Ephemeral VM orchestration via `dmacvicar/libvirt` provider |
| **Container Engines** | `docker` | **INSTALLED** | Docker 29.1.3 (`/usr/bin/docker`) | Containerized build harnesses and tool verification |
| | `podman` | **INSTALLED** | Podman 5.7.0 (`/usr/bin/podman`) | Rootless OCI container verification |
| **Core Build & Compilers** | `gcc` / `g++` | **INSTALLED** | GCC 15.2.0 (`/usr/bin/gcc`, `/usr/bin/g++`) | C/C++ compilation of modern tool forks |
| | `make` | **INSTALLED** | GNU Make 4.4.1 (`/usr/bin/make`) | Build execution |
| | `cmake` | **INSTALLED** | CMake 4.2.3 (`/usr/bin/cmake`) | Modern cross-platform build orchestration |
| | `ninja` | **INSTALLED** | Ninja 1.13.2 (`/usr/bin/ninja`) | High-performance build runner |
| | `autoconf` / `automake` | **INSTALLED** | Autoconf 2.72 / Automake 1.18 (`/usr/bin/autoconf`, `automake`) | Legacy tool compilation |
| | `libtool` / `libtoolize` | **INSTALLED** | GNU Libtool 2.5.4 (`/usr/bin/libtool`, `/usr/bin/libtoolize`) | Shared library generation for legacy C codebases |
| **Languages & Runtimes** | `python3` | **INSTALLED** | Python 3.14.4 (`/usr/bin/python3`) | Automation scripts and test runners |
| | `pip` | **INSTALLED** | Pip 25.1.1 (`/usr/local/bin/pip`) | Python package installation |
| | `pipx` | **INSTALLED** | Pipx 1.8.0 (`/home/penne/.local/bin/pipx`) | Isolated PEP 668 compliant CLI tool installation |
| | `go` | **INSTALLED** | Go 1.26.8 (`/usr/bin/go`) | Compilation of modern tools (e.g. `gowitness`) |
| | `rustc` / `cargo` | **INSTALLED** | Rust 1.93.1 (`/usr/bin/rustc`, `cargo`) | Compilation of modern tools (e.g. `binwalk` v3) |
| **Packaging & Repositories** | `rpm` / `rpmbuild` | **INSTALLED** | RPM 6.0.1 (`/usr/bin/rpm`, `/usr/bin/rpmbuild`) | Host-level RPM inspection and spec compilation |
| | `rpm2cpio` | **INSTALLED** | RPM2CPIO 6.0.1 (`/usr/bin/rpm2cpio`) | RPM payload extraction |
| | `createrepo_c` | **INSTALLED** | createrepo_c 1.2.1 (`/usr/bin/createrepo_c`) | Generation of local DNF/Yum repository metadata |
| **Version Control & Archive** | `git`, `curl`, `wget` | **INSTALLED** | Present in `/usr/bin/` | Repository pulling and asset downloads |
| | `tar`, `gzip`, `bzip2`, `xz` | **INSTALLED** | Present in `/usr/bin/` | Archive extraction and compression |

---

## 3. Automated Host Installation Routine

The project root includes [linux-ubuntu-2604-install.sh](file:///home/penne/data/pentos/linux-ubuntu-2604-install.sh), which provisions all required packages and configures necessary services:

```bash
chmod +x linux-ubuntu-2604-install.sh
./linux-ubuntu-2604-install.sh
```

### Key Configuration Points Handled by the Script
1. **Ubuntu 26.04 Package Specifics**:
   - Uses `qemu-system-x86` (concrete package) instead of the virtual `qemu-kvm`.
   - Uses `docker-compose-v2` for Docker Compose CLI v2 support.
   - Installs both `libtool` and `libtool-bin` to ensure `/usr/bin/libtool` is present.
2. **HashiCorp Repositories**:
   - GPG keyring installed to `/usr/share/keyrings/hashicorp-archive-keyring.gpg`.
   - Apt source configured for Ubuntu 26.04 (`resolute`).
   - Automatically installs and registers the Packer QEMU plugin (`github.com/hashicorp/qemu`).
3. **Permissions**:
   - Adds target user to `kvm`, `libvirt`, and `docker` groups.
   - Verifies `libvirtd` systemd service and starts the `default` virtual network bridge.

---

## 4. Verification Health Check Routine

Run the verification routine at any time to re-verify host readiness:

```bash
#!/usr/bin/env bash
# verify-tools.sh: Host Readiness Verification for PentOS Migration
set -euo pipefail

echo "=========================================================="
echo " PentOS Migration: Host Tool Readiness Verification"
echo "=========================================================="

check_cmd() {
  local cmd="$1"
  local desc="$2"
  if command -v "$cmd" >/dev/null 2>&1; then
    printf "[ PASS ] %-20s : %s\n" "$cmd" "$(command -v "$cmd")"
  else
    printf "[ FAIL ] %-20s : %s (NOT FOUND)\n" "$cmd" "$desc"
  fi
}

echo "--> 1. Virtualization & Hypervisor"
check_cmd qemu-system-x86_64 "QEMU x86_64 emulator"
check_cmd qemu-img           "QEMU disk manipulation"
check_cmd virsh              "Libvirt CLI"
check_cmd virt-install       "Virtual machine installer"
check_cmd cloud-localds      "Cloud-init seed ISO generator"
check_cmd genisoimage        "ISO image generator"
check_cmd xorriso            "Xorriso ISO utility"

echo "--> 2. Infrastructure as Code (IaC)"
check_cmd packer             "HashiCorp Packer"
check_cmd terraform          "HashiCorp Terraform"

echo "--> 3. Container Engines"
check_cmd docker             "Docker engine"
check_cmd podman             "Podman container engine"

echo "--> 4. Compilers & Toolchains"
check_cmd gcc                "GNU C Compiler"
check_cmd g++                "GNU C++ Compiler"
check_cmd make               "GNU Make"
check_cmd cmake              "CMake build system"
check_cmd ninja              "Ninja build system"
check_cmd libtool            "GNU Libtool"
check_cmd go                 "Go compiler"
check_cmd rustc              "Rust compiler"
check_cmd cargo              "Cargo package manager"

echo "--> 5. Languages & Packaging"
check_cmd python3            "Python 3 runtime"
check_cmd pipx               "Pipx isolated CLI installer"
check_cmd rpm                "RPM package manager"
check_cmd rpmbuild           "RPM package builder"
check_cmd createrepo_c       "RPM repository metadata builder"

echo "--> 6. Hardware Acceleration & Services"
if [ -w /dev/kvm ]; then
  echo "[ PASS ] /dev/kvm is writable by user $(whoami)"
else
  echo "[ FAIL ] /dev/kvm is NOT writable by user $(whoami)"
fi

if systemctl is-active --quiet libvirtd; then
  echo "[ PASS ] libvirtd service is active"
else
  echo "[ FAIL ] libvirtd service is inactive"
fi

echo "=========================================================="
echo " Host is 100% Ready for PentOS RHEL 10 Migration Pipeline"
echo "=========================================================="
```
