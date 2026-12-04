# PentOS

#### Modernized Enterprise Penetration Testing Platform for CentOS Stream 10 (RHEL 10-Compatible) & Ubuntu 24.04 LTS

[![CentOS 10 / RHEL 10](https://img.shields.io/badge/Target-CentOS%2010%20%2F%20RHEL%2010-red.svg)](https://www.centos.org/)
[![Ubuntu 24.04 LTS](https://img.shields.io/badge/Target-Ubuntu%2024.04%20LTS-E95420.svg)](https://ubuntu.com/)
[![Kernel](https://img.shields.io/badge/Kernel-6.x%20x86__64-blue.svg)](https://kernel.org/)
[![Python](https://img.shields.io/badge/Python-3.12%2B%20%7C%20PEP%20668-yellow.svg)](https://peps.python.org/pep-0668/)
[![License](https://img.shields.io/badge/License-GPL--2.0-green.svg)](LICENSE)

---

## Overview

**PentOS** is a hardened penetration testing, vulnerability assessment, and signal intelligence operating system built for security engineers, red teams, and compliance auditors.

PentOS ships as two parallel, automated tracks—**CentOS Stream 10 (RHEL 10-compatible)** and **Ubuntu 24.04 LTS**—and produces three deployment artifacts from the same Infrastructure-as-Code pipeline:
1. **Hardened Golden VM Images (`.qcow2`)** baked with Packer, verified in ephemeral Terraform/Libvirt VMs, and audited with OpenSCAP.
2. **Bootable, Installable Hybrid Live USB ISOs (`.iso`)** with UEFI Secure Boot + Legacy BIOS support, GNOME Live Desktop, and GUI bare-metal installers (**Calamares** on Ubuntu 24.04, **Anaconda Live** on CentOS 10).
3. **Production Docker Containers** mirroring both golden images for portable CLI/lab workflows.

### Key Capabilities
- **Modernized Penetration Stack**: Rapid7 Metasploit with PostgreSQL 16, Bleeding-Jumbo John the Ripper (OpenSSL 3.x), Masscan (GCC 14 C99), NetExec (`nxc`), OWASP ZAP (Java 21), and GoWitness.
- **PEP 668 Compliant Python Environment**: Isolated security tooling via `/opt/pentos/venvs/pentos-sec` and `pipx`.
- **Software Defined Radio (SDR)**: GNU Radio 3.10+ with Python 3 / pybind11 bindings and drivers for RTL-SDR, HackRF, BladeRF, AirSpy, and Gqrx.
- **Enterprise Security Hardening**:
  - **CentOS 10 / RHEL 10**: SELinux Enforcing (with offline `setfiles` relabeling), declarative PAM via `authselect`, 64-bit `auditd` (`augenrules`), system-wide `crypto-policies`, and OpenSCAP STIG/CIS compliance audits.
  - **Ubuntu 24.04 LTS**: AppArmor, UFW firewall, hardened PAM, `auditd`, and OpenSCAP CIS/STIG compliance audits.

---

## Build Platform & Verified Test Hardware

### Build Host Platform
The golden image and Live ISO pipeline is developed and validated on:
- **OS**: Ubuntu 26.04.1 LTS (`x86_64`, Linux `7.0.0-44-generic`)
- **CPU / RAM**: AMD Ryzen 7 7435HS (16 threads, KVM hardware virtualization), 64 GB RAM
- **Disk**: ~40+ GB free workspace for QCOW2 images, temporary ext4/SquashFS staging, and hybrid ISOs

### Verified Bare-Metal Test Laptop
Both Live USB ISOs and full SSD installations have been tested and verified on bare metal:
- **Model**: **Dell XPS 15 9500 (2021)** (BIOS `1.40.0`, UEFI with Secure Boot supported)
- **Storage**: Dual NVMe (`nvme0n1` 2 TB Samsung 970 EVO Plus target SSD + `nvme1n1` 1 TB Windows NVMe)
- **Graphics**: Intel Comet Lake iGPU (`i915`, primary display) + NVIDIA GeForce GTX 1650 Ti (`TU117` / `nouveau`)
- **Connectivity & Peripherals**: Intel Wi-Fi (`iwlwifi`), Intel Bluetooth, USB-C / Thunderbolt Ethernet & docks (`cdc_ncm`), Realtek ALC289 audio, TPM 2.0

---

## Required Host Tools

Initialize the STIG Ansible role submodules (`cs10-stig` and `ubuntu24-stig`) and run the host bootstrap script on Ubuntu 24.04 / 26.04 to install all required tooling:

```bash
git submodule update --init --recursive
sudo ./linux-ubuntu-2604-install.sh
```

### Tool Breakdown by Stage
| Stage | Required Host Packages / Binaries |
| :--- | :--- |
| **VM Baking & Orchestration** | `qemu-kvm`, `qemu-utils` (`qemu-nbd`), `libvirt-daemon-system`, `ovmf` (UEFI/Secure Boot testing), `packer`, `terraform` (`terraform-provider-libvirt`) |
| **Security Hardening (STIG)** | `ansible` (`ansible-playbook`, `ansible-galaxy` with `community.general` & `ansible.posix` collections for `lockdowns/ansible/cs10-stig` & `lockdowns/ansible/ubuntu24-stig`) |
| **Live Hybrid ISO Packaging** | `squashfs-tools` (`mksquashfs`, `unsquashfs`), `xorriso`, `p7zip-full` (`7z`), `dosfstools` (`mkfs.vfat`), `e2fsprogs` (`mkfs.ext4`), `lvm2`, `parted`, `rsync`, `util-linux` (`partx`), `coreutils` (`sha256sum`) |
| **Containers** | `docker.io` (or Docker Engine) and Docker Compose v2 (`docker compose`) |
| **Automated Test Suites** | `python3-pytest`, `bats` |

> **Base Installation ISOs**: Download the upstream installer ISOs into `img/` before running Packer or the Live ISO builders:
> - `./img/download-ubuntu-24.04-iso.sh` → `img/ubuntu-24.04.5.1-desktop-amd64.iso`
> - `./img/download-rhel10-boot-iso.sh` → `img/rhel-10.3-x86_64-boot.iso` *(defaults to public CentOS Stream 10 boot ISO, or pass `ISO_URL=...` for RHEL 10.3; Kickstart pulls OS packages from `mirror.stream.centos.org/10-stream/`)*

---

## Selecting Software Packages to Install

PentOS separates **security tool selection** from **base OS/desktop packages** so operators and ISO/ISSM reviewers can customize what gets installed without editing core build logic:

### 1. Security Tools (ISO/ISSM Approval Manifest — `TOOL_APPROVALS.csv`)
All 107 penetration testing, red team, and SDR tools are controlled declaratively in **[TOOL_APPROVALS.csv](TOOL_APPROVALS.csv)** (columns: `approved,name,tactic,purpose,source`).

1. Open `TOOL_APPROVALS.csv` in any text editor or spreadsheet app (Excel, LibreOffice Calc, Google Sheets).
2. Set the `approved` column to **`YES`** (or `TRUE`) to include a tool, or **`NO`** (or `FALSE`) to omit it.
3. Run the approval-governed installer for your target OS (optionally passing a custom/dated CSV manifest):
   ```bash
   # CentOS 10 (logs to infra/common/output/tool-approval-audit.log)
   ./build/pentos-build-approved-tools.sh [optional/path/to/manifest.csv]

   # Ubuntu 24.04 LTS (logs to infra/common/output/tool-approval-audit-ubuntu.log)
   ./build/pentos-ubuntu-build-approved-tools.sh [optional/path/to/manifest.csv]
   ```
   See **[TOOL_APPROVALS.md](TOOL_APPROVALS.md)** for the complete 107-tool catalog, MITRE ATT&CK tactic mappings, and audit log details.

### 2. Base OS, Desktop & Installer Packages
To add or remove base operating system packages, desktop groups, or hardware drivers before baking images:
- **CentOS 10**:
  - Edit the `%packages` section in **[infra/rhel/kickstart/ks.cfg](infra/rhel/kickstart/ks.cfg)** (defaults to `@workstation-product-environment`, `@development-tools`, `anaconda`, `openscap`, `scap-security-guide`, UEFI/Secure Boot packages).
  - Additional provisioning and Live ISO packages live in **[infra/rhel/packer/centos10-pentos.pkr.hcl](infra/rhel/packer/centos10-pentos.pkr.hcl)** and **[infra/rhel/scripts/build-live-iso-rhel.sh](infra/rhel/scripts/build-live-iso-rhel.sh)**.
- **Ubuntu 24.04 LTS**:
  - Edit `source.id` (`ubuntu-desktop-minimal`) and `packages:` in **[infra/ubuntu/autoinstall/user-data](infra/ubuntu/autoinstall/user-data)**.
  - Additional provisioning and Live/EFI packages live in **[infra/ubuntu/packer/ubuntu2404-pentos.pkr.hcl](infra/ubuntu/packer/ubuntu2404-pentos.pkr.hcl)** and **[infra/ubuntu/scripts/build-live-iso-ubuntu.sh](infra/ubuntu/scripts/build-live-iso-ubuntu.sh)**.
  - Live-only packages removed automatically on SSD installation (`casper`, `calamares`) are controlled in **[infra/ubuntu/live/calamares/packages.conf](infra/ubuntu/live/calamares/packages.conf)**.
- **Docker Containers**:
  - Customize container-specific packages in **[Dockerfile.centos10](Dockerfile.centos10)** and **[Dockerfile.ubuntu2404](Dockerfile.ubuntu2404)**.

---

## End-to-End Build Process

### One-Command Full Build (All QEMU, Live ISO & Docker Artifacts)
To run a complete, unattended build of both CentOS Stream 10 and Ubuntu 24.04 LTS (QEMU golden QCOW2, Live Hybrid ISO, and Docker container) using the version in `VERSION.txt`:

```bash
# Fresh end-to-end build (re-bakes Packer base QCOW2s, applies STIGs, builds Live ISOs & Docker images)
./build-all.sh --force-bake --no-cache

# Standard rebuild (reuses existing Packer base QCOW2s if present, re-applies STIGs, Live ISOs & Docker)
./build-all.sh

# Build a single OS track
./build-all.sh --centos-only
./build-all.sh --ubuntu-only
```

### 1. Bake Base Golden Images (Packer)
```bash
# CentOS Stream 10 (RHEL 10-compatible, GNOME Workstation + Anaconda + UEFI/Secure Boot)
packer build -force \
  -var-file=infra/rhel/packer/variables.pkrvars.hcl \
  infra/rhel/packer/centos10-pentos.pkr.hcl

# Ubuntu 24.04 LTS (GNOME Desktop + Casper + Calamares + Dual BIOS/UEFI GRUB)
packer build -force \
  -var-file=infra/ubuntu/packer/variables-ubuntu.pkrvars.hcl \
  infra/ubuntu/packer/ubuntu2404-pentos.pkr.hcl
```

### 2. Verify, Harden (OpenSCAP), and Archive Golden Images
```bash
# CentOS 10 / RHEL 10 pipeline (Terraform VM -> Tool Verification -> STIG Lockdown/Audit -> QCOW2 Master)
./infra/rhel/scripts/build-gold-pipeline-rhel.sh

# Ubuntu 24.04 LTS pipeline (Terraform VM -> Tool Verification -> Hardening/SCAP Audit -> QCOW2 Master)
./infra/ubuntu/scripts/build-gold-pipeline-ubuntu.sh
```
Golden master images are written to `infra/common/images/`:
- `infra/common/images/pentos-centos10-v0.1.0.qcow2` (and `.sha256`, `.json`)
- `infra/common/images/pentos-ubuntu2404-v0.1.0.qcow2` (and `.sha256`, `.json`)

> **Public DISA SCAP 1.3 STIG Benchmarks**: OpenSCAP compliance audits prioritize the publicly downloadable DISA STIG SCAP 1.3 Benchmark ZIPs from [public.cyber.mil/stigs/scap/](https://public.cyber.mil/stigs/scap/):
> - Ubuntu 24.04 LTS: `audit/ubuntu2404/U_CAN_Ubuntu_24-04_LTS_*_STIG_SCAP_1-3_Benchmark.zip` (default profile: `xccdf_mil.disa.stig_profile_MAC-1_Sensitive`, matching Ubuntu 24.04 CPE natively—avoiding Ubuntu 22.04 `ssg-debderived` `notapplicable` mismatches)
> - CentOS 10 / RHEL 10: `audit/centos10/U_RHEL_10_*_STIG_SCAP_1-3_Benchmark.zip` alongside `scap-security-guide` (`ssg-rhel10-ds.xml` / `ssg-cs10-ds.xml`)

### 3. Build Bootable Hybrid Live USB ISOs
Build each Live ISO individually or build both together:

```bash
# PentOS Ubuntu 24.04 LTS Live ISO (Casper + SquashFS + Calamares GUI Installer)
./infra/ubuntu/scripts/build-live-iso-ubuntu.sh

# PentOS CentOS 10 Live ISO (Dracut 90dmsquash-live + GNOME + Anaconda Live GUI + Secure Boot)
./infra/rhel/scripts/build-live-iso-rhel.sh

# Or build both Live ISOs sequentially
./infra/common/scripts/build-live-isos.sh
```

What the Live ISO builders automatically handle:
- **Ubuntu 24.04 (`build-live-iso-ubuntu.sh`)**:
  - Ensures dual BIOS (`grub-pc`, `grub-pc-bin`) + UEFI/Secure Boot (`grub-efi-amd64-bin`, `grub-efi-amd64-signed`, `shim-signed`, `efibootmgr`) GRUB packages are present for offline installation.
  - Injects full Calamares configs (`welcome.conf`, `partition.conf` with `partitionLayout`, `users.conf`, `displaymanager.conf`, `bootloader.conf`, offline `packages.conf`, and post-unpack Live artifact cleanup).
  - Packages a hybrid MBR (`0xEF` ESP) + UEFI El Torito ISO (`pentos-ubuntu2404-live-v0.1.0.iso`).
- **CentOS 10 (`build-live-iso-rhel.sh`)**:
  - Ensures GNOME Workstation (`gdm`, `gnome-shell`, `gnome-shell-extension-desktop-icons`), Anaconda 40.22 GUI (`anaconda`, `anaconda-gui`, `anaconda-tui`, `xhost`), and CentOS-signed UEFI binaries (`shim-x64`, `grub2-efi-x64`, `efibootmgr`) are installed.
  - Injects the custom `90dmsquash-live` Dracut module and builds a non-hostonly live initramfs (omitting unmaintained `cnic`/`bnx2i` drivers).
  - Aligns `EFI/BOOT/BOOTX64.EFI` and `grubx64.efi` with CentOS Stream 10's signing key so **UEFI Secure Boot** works out of the box.
  - Runs offline `setfiles -F` SELinux relabeling across both the golden image and `LiveOS/rootfs.img` so **SELinux Enforcing** boots with zero `unlabeled_t` AVC denials.
  - Pins **Install PentOS CentOS 10** on the Live Desktop/Dash and installs a one-shot `pentos-cleanup-installed.service` (`ConditionKernelCommandLine=!rd.live.image`) that automatically removes all Live-only shortcuts, autologin, and sudoers on first boot of an installed SSD.

---

## Creating a Live USB Drive

Identify your target USB block device with `lsblk` (for example `/dev/sdb` — **always write to the whole disk `/dev/sdX`, never a partition like `/dev/sdX1`**), unmount any auto-mounted partitions, and flash with `dd`:

```bash
# Unmount any auto-mounted USB partitions first
sudo umount /dev/sdX* 2>/dev/null || true

# Option 1: Flash PentOS Ubuntu 24.04 LTS Live USB
sudo dd if=infra/common/images/pentos-ubuntu2404-live-v0.1.0.iso of=/dev/sdX bs=4M status=progress conv=fsync

# Option 2: Flash PentOS CentOS 10 Live USB
sudo dd if=infra/common/images/pentos-centos10-live-v0.1.0.iso of=/dev/sdX bs=4M status=progress conv=fsync

sudo sync
```

---

## Installing to a Laptop (Dell XPS 15 9500)

### 1. Boot the Live USB
1. Plug in the flashed USB drive, power on the Dell XPS 15 9500, and press **F12** at the Dell logo to open the UEFI One-Time Boot Menu.
2. **Note on Dual UEFI USB Entries**: Hybrid ISOs expose both an El Torito UEFI boot catalog (`Partition 1`) and a standard `0xEF` FAT EFI System Partition (`Partition 2`). Both boot the same Live OS; selecting **Partition 2** is recommended on USB flash drives.
3. Both ISOs boot directly into a live GNOME desktop with autologin enabled for `penne`.
   - **Live Credentials**: `penne` / `pentest` (passwordless `sudo` on Live USB) | `root` / `pentestroot123!` (CentOS 10)

### 2. Run the Bare-Metal Installer
- **PentOS Ubuntu 24.04 LTS (Calamares)**:
  - Open **Install PentOS Linux** from the App Launcher (or right-click the Desktop icon → **Allow Launching**), or run in a terminal **as `penne`** (without `sudo`):
    ```bash
    /usr/local/bin/pentos-installer
    ```
  - Select your target NVMe SSD (e.g., `/dev/nvme0n1`), choose **Erase disk** (automatically creates 300 MiB FAT32 `/boot/efi` + `100%` ext4 `/` + optional LUKS encryption), create your operator account, and click **Install**.
  - On completion, Calamares installs UEFI GRUB + signed Shim, purges `casper`/`calamares`, removes Live autologin/shortcuts, and prompts to reboot.
- **PentOS CentOS 10 (Anaconda Live)**:
  - Click **Install PentOS CentOS 10** on the Live Desktop or GNOME Dash (or press **Super** and search `Install PentOS`), or run in a terminal **as `penne`** (without `sudo`):
    ```bash
    /usr/local/bin/pentos-installer
    ```
  - Select your target NVMe SSD, configure partitioning/encryption and your user account, and click **Begin Installation**.
  - On first boot of the installed SSD, `pentos-cleanup-installed.service` automatically removes the Live installer icons, Dash pin, Live sudoers, and Live autologin before GDM starts.

---

## Docker Container Options

For portable CLI assessments, CI/CD verification, or running the PentOS toolset without a VM or bare-metal install, PentOS provides full Docker images mirroring both golden images:

### Build & Verify Containers
```bash
# RHEL 10 / CentOS 10 container build & automated verification
./docker-build-rhel.sh

# Ubuntu 24.04 LTS container build & automated verification
./docker-build-ubuntu.sh
```

### Launch Interactive Security Sessions
```bash
# RHEL 10 / CentOS 10 interactive container (host networking + NET_RAW/NET_ADMIN capabilities)
docker compose -f docker-rhel.yml run --rm pentos

# Ubuntu 24.04 LTS interactive container
docker compose -f docker-compose.ubuntu.yml run --rm pentos-ubuntu
```

### Run Automated In-Guest / Container Test Suites
```bash
./test/run_tests.sh
```

---

## Documentation Quick Links

- **[USER_GUIDE.md](USER_GUIDE.md)**: Operator and developer guide covering virtualization workflows, tool invocations, and test suites.
- **[BUILD_TOOLS.md](BUILD_TOOLS.md)**: Host tooling prerequisites and verification audit.
- **[ROADMAP.md](ROADMAP.md)**: Full 5-phase migration roadmap and architecture record.
- **[RELEASE_NOTES.md](RELEASE_NOTES.md)**: Release notes detailing CentOS 7 to RHEL 10 / Ubuntu 24.04 modernization.
- **[TOOL_APPROVALS.md](TOOL_APPROVALS.md)** & **[TOOL_APPROVALS.csv](TOOL_APPROVALS.csv)**: ISO/ISSM tool governance documentation.

---

## Project Structure

```text
pentos/
├── linux-ubuntu-2604-install.sh      # Host prerequisite installer (Ubuntu 24.04 / 26.04)
├── docker-build-rhel.sh              # RHEL 10 / CentOS 10 container build & verification orchestrator
├── docker-build-ubuntu.sh            # Ubuntu 24.04 container build & verification orchestrator
├── Dockerfile.centos10                 # Production container mirroring CentOS 10 / RHEL 10 golden image
├── Dockerfile.ubuntu2404             # Production container mirroring Ubuntu 24.04 golden image
├── docker-rhel.yml                   # RHEL 10 / CentOS 10 Docker Compose config
├── docker-compose.ubuntu.yml         # Ubuntu 24.04 Docker Compose config
├── entrypoint-rhel.sh                # RHEL 10 / CentOS 10 container entrypoint
├── entrypoint-ubuntu.sh              # Ubuntu 24.04 container entrypoint
├── build/                            # Package deployment & security tool build scripts
├── img/                              # Upstream base installer ISOs (not committed to Git)
├── infra/                            # Infrastructure-as-Code pipeline
│   ├── common/
│   │   ├── images/                   # Golden QCOW2 masters & Bootable Hybrid Live ISOs
│   │   └── scripts/                  # Shared Live ISO orchestrator (build-live-isos.sh)
│   ├── rhel/                         # CentOS 10 / RHEL 10 (Packer, Kickstart, Terraform, Dracut 90dmsquash-live, Anaconda Live ISO builder)
│   └── ubuntu/                       # Ubuntu 24.04 LTS (Packer, Autoinstall, Terraform, Calamares Live ISO builder)
├── lockdowns/                        # OpenSCAP STIG/CIS, authselect, auditd, AppArmor, UFW hardening
├── rpmbuild/                         # RPM 4.20+ spec files and build automation
├── test/                             # Pytest and Bats automated test suites
├── BUILD_TOOLS.md                    # Host tooling verification audit
├── ROADMAP.md                        # Migration roadmap and execution plan
├── RELEASE_NOTES.md                  # Release notes
├── TOOL_APPROVALS.csv                # ISO/ISSM tool governance spreadsheet
├── TOOL_APPROVALS.md                 # ISO/ISSM tool governance guide
└── USER_GUIDE.md                     # Operator and developer guide
```
