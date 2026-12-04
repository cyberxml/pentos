# PentOS Migration Roadmap: CentOS 7 to Red Hat Enterprise Linux 10 (RHEL 10)

## Executive Summary

PentOS was originally engineered as a specialized penetration testing and security assessment operating system built on CentOS 7 (specifically CentOS 7 Everything 1511, Linux Kernel 3.10, Python 2.7, Yum, and legacy init/network scripts). With CentOS 7 having reached official End of Life (EOL) on June 30, 2024, migrating the platform to **Red Hat Enterprise Linux 10 (RHEL 10)** is necessary to maintain security posture, hardware compatibility, modern kernel capabilities (Linux 6.x), enterprise compliance (OpenSCAP STIG/CIS for RHEL 10), and contemporary penetration testing and Software Defined Radio (SDR) toolchains.

This roadmap outlines the complete technical strategy, architectural transition, codebase refactoring, and automated virtualization verification pipeline required to migrate PentOS to RHEL 10.

---

## 1. Virtualization & Continuous Verification Architecture

To run unit tests, verify software installations, and test C/C++ and Python compilations without manual intervention or host system pollution, PentOS will adopt an automated, ephemeral virtualization stack running on an **Ubuntu 26.04 LTS host**.

```
+-----------------------------------------------------------------------------------------+
|                                    Ubuntu 26.04 LTS Host                                |
|                                                                                         |
|  +-----------------------------------------------------------------------------------+  |
|  |                     Antigravity Project Folder (`infra/`)                         |  |
|  |                                                                                   |  |
|  |   [Packer HCL2 Template]         [Kickstart ks.cfg]       [Terraform Libvirt HCL] |  |
|  +-----------------------------------------------------------------------------------+  |
|             |                                                                |          |
|             v (Packer qemu Builder)                                          |          |
|  +-------------------------------+                                           |          |
|  |  RHEL 10 ISO (img/rhel-*.iso) |                                           |          |
|  |       + Kickstart HTTP        |                                           |          |
|  |               |               |                                           |          |
|  |               v               |                                           |          |
|  |    Golden Base Image (.qcow2) |-------------------------------------------+          |
|  +-------------------------------+                                           |          |
|                                                                              v          |
|                                                              +-----------------------+  |
|                                                              |  Terraform + Libvirt  |  |
|                                                              |  (COW Volume + Cloud- |  |
|                                                              |   Init Provisioner)   |  |
|                                                              +-----------------------+  |
|                                                                          |              |
|                                                                          v              |
|                                                              +-----------------------+  |
|                                                              | Ephemeral Test VM     |  |
|                                                              | - Verify Compilations |  |
|                                                              | - Run Unit Tests      |  |
|                                                              | - Test OpenSCAP Rules |  |
|                                                              | - Inspect Serial Logs |  |
|                                                              +-----------------------+  |
+-----------------------------------------------------------------------------------------+
```

### 1.1 Stack Component Breakdown

1. **Image Baking (Packer + Kickstart)**:
   - **Host Builder**: Packer `qemu` builder running natively on Ubuntu 26.04.
   - **Installation Source**: Boots `/home/penne/data/pentos/img/rhel-10.3-x86_64-boot.iso` (or network install tree).
   - **Automation**: An automated HTTP Kickstart (`ks.cfg`) serves installation directives, disk partitioning (GPT/EFI + XFS/LUKS2), core user accounts, DNF repository configurations, and initial provisioning scripts.
   - **Artifact**: A pristine, hardened, compressed `.qcow2` golden base image (`output/pentos-centos10-base.qcow2`).

2. **VM Management & Ephemeral Test Harness (Terraform + libvirt)**:
   - **Provider**: `dmacvicar/libvirt` provider interfacing with local `libvirtd` and KVM hardware virtualization on the Ubuntu host.
   - **Storage Strategy**: Creates lightweight Copy-on-Write (COW) ephemeral disks backed by the immutable Packer-baked `.qcow2` base image.
   - **Configuration Injection**: Uses `cloud-init` to inject SSH keys, test runner environments, network configurations, and verification scripts into the test instance.
   - **Lifecycle**: Automated spin-up (`terraform apply -auto-approve`), test execution, serial log capture, and guaranteed teardown (`terraform destroy -auto-approve`) within seconds.

3. **Antigravity Setup & Agent-First Automation**:
   - Centralizes Packer templates, Kickstart configurations, Terraform definitions, and provisioning scripts into an Antigravity project directory: `infra/`.
   - The Antigravity agent executes headless validation (`packer validate`), orchestrates builds, monitors serial console outputs, analyzes logs for compiler/dependency failures, and iterates autonomously on remediation.

---

## 2. Codebase Audit & CentOS 7 vs. RHEL 10 Gap Analysis

A comprehensive audit of the `pentos` repository reveals substantial architectural divergence between the legacy CentOS 7 baseline and RHEL 10. Every component requires explicit remediation.

| Component / Layer | PentOS Legacy (CentOS 7) | Target State (RHEL 10) | Required Migration Actions & Remediation |
| :--- | :--- | :--- | :--- |
| **Package Manager** | `yum` / RPM 4.11 | `dnf` / `dnf5` / RPM 4.20+ | Replace all `yum` invocations with `dnf`. Refactor spec files to comply with modern RPM macro standards and RPM 4.20 strict parsing. |
| **Software Repositories** | CentOS 7 Base, EPEL 7, `pentos.repo` (CentOS 7 URLs) | RHEL 10 BaseOS, AppStream, CodeReady Linux Builder (CRB), EPEL 10 | Update repository definitions; replace legacy Fedora 26/CentOS 7 mirror links with RHEL 10 CRB and EPEL 10 repositories. |
| **Network Configuration** | `/etc/sysconfig/network-scripts/ifcfg-eth0` | NetworkManager keyfiles (`/etc/NetworkManager/system-connections/`) | `network-scripts` is removed. Migrate all network initialization scripts to `nmcli` or declarative NetworkManager `.nmconnection` keyfiles. |
| **Python Runtime** | Python 2.7 (system default), `python34-pip` | Python 3.12+ (system default). Python 2 completely removed. | Rewrite/upgrade all Python 2 tools to Python 3. Enforce virtual environments or `pipx` to satisfy PEP 668 (externally managed environment). |
| **C/C++ Toolchain** | GCC 4.8.5, C90/C99 default, glibc 2.17 | GCC 14+, C17/C23 default, glibc 2.39+, modern binutils | Enable strict function prototypes. Fix compilation failures caused by `-Werror=implicit-function-declaration` and `-Werror=implicit-int`. |
| **Security Compliance** | SCAP Security Guide for CentOS 6 (`ssg-centos6-*`), legacy CCE rules | `scap-security-guide` for RHEL 10 (`ssg-rhel10-ds.xml`), DISA STIG, CIS RHEL 10 profiles | Retire obsolete `lockdowns/cce` scripts and CentOS 6 SSG XMLs. Migrate to modern OpenSCAP tailoring files and `oscap` remediation profiles for RHEL 10. |
| **PAM & Authentication** | Direct file editing of `/etc/pam.d/system-auth` | `authselect` tool suite | Cease manual PAM file overwrites. Use `authselect select sssd with-mkhomedir` and custom `authselect` profiles. |
| **Crypto Policies** | Unrestricted / Legacy OpenSSL 1.0.2 | System-wide Crypto Policies (`update-crypto-policies`), OpenSSL 3.x | Configure system crypto policies (`DEFAULT` or `FIPS`). Migrate legacy SSL/TLS scripts away from deprecated ciphers and protocols. |
| **Desktop Environment** | GNOME 3.28 on X11, legacy `.desktop` launchers | GNOME 40+ on Wayland / XWayland | Validate XDG `.desktop` files in `menu/` for Wayland compatibility and standardized XDG category paths. |
| **SDR Toolchain** | GNU Radio 3.7 (Python 2, Boost 1.48), legacy Qt4 | GNU Radio 3.10+ (Python 3, pybind11, modern Boost, Qt5/6) | Rewrite `pentos-build-sdr.sh` to use upstream Fedora/EPEL 10 packages or compile modern CMake trees with C++17/Python 3 bindings. |

---

## 3. Detailed Tooling Inventory & Remediation Matrix

The PentOS repository contains legacy third-party tools, custom RPM specs, and ad-hoc shell installations in `build/`, `rpmbuild/`, and `lockdowns/`. The table below establishes the direct migration path for each utility.

### 3.1 Base & EPEL Packages (`pentos-build-2-base.sh`, `pentos-build-3-epel.sh`)

| Legacy Package / Tool | Status in RHEL 10 | Target Replacement / Modernization Strategy |
| :--- | :--- | :--- |
| `xulrunner` | Obsolete / Removed | Remove dependency. Modern web rendering uses headless Chromium, Firefox, or Playwright. |
| `wireshark-gnome` | Removed | Replace with `wireshark-qt` and `wireshark-cli` (`tshark`). |
| `python-matplotlib`, `python-pillow`, `python-tornado` | Removed (Python 2) | Replace with `python3-matplotlib`, `python3-pillow`, `python3-tornado` via AppStream/EPEL 10. |
| `m2crypto` | Python 2 variant removed | Replace with `python3-m2crypto` or standard `cryptography` library. |
| `CutyCapt`, `phantomjs` | Obsolete (Qt4/WebKit) | Deprecate. Replace screenshot automation with `gowitness` (Go) or `eyewitness` (Python 3 + Chromium). |
| `clamav`, `nikto`, `hydra`, `nmap` | Maintained in EPEL / AppStream | Install via `dnf install -y nmap nikto hydra clamav clamd`. |
| `ntfs-3g`, `p7zip`, `dc3dd`, `ddrescue` | Maintained in EPEL 10 | Retain via EPEL 10. |
| `rsh`, `telnet` (client/servers) | Deprecated / Insecure | Restrict to secure modern equivalents (`openssh-clients`) unless explicitly retained in isolated test sandboxes. |

### 3.2 Custom RPMs & Manual Applications (`pentos-build-4-rpm.sh`, `pentos-build-6-manual.sh`)

| Application / Script | Legacy Mechanism | RHEL 10 Migration Action |
| :--- | :--- | :--- |
| **Aircrack-ng** (`pentos-aircrack.spec`) | Compiles 1.2-rc4 from source | Update RPM spec to Aircrack-ng 1.7+. Build with modern OpenSSL 3.x, libnl3, and GCC 14 support. |
| **Responder** (`pentos-responder.spec`) | Responder 2.3 (Python 2) | Update to Responder v3.1+ (native Python 3). Package via clean RPM spec or deploy under `/opt/pentos/tools/responder` with a dedicated virtual environment. |
| **Creddump** (`pentos-creddump.spec`) | Python 2 dump tool | Replace with `creddump7` (Python 3 port) or integrate Impacket's `secretsdump.py`. |
| **W3AF** (`pentos-build-w3af.sh`) | Dead Python 2.7 framework | Deprecate W3AF. Migrate primary DAST capabilities to modern OWASP ZAP (packaged via native tarball/container) or Caido. |
| **HTTPScreenshot** (`pentos-httpscreenshot.spec.stub`) | Uses PhantomJS binary | Deprecate. Replace with `gowitness` (single standalone Golang binary) or `eyewitness`. |
| **SQLMap** (`pentos-build-sqlmap.sh`) | Git clone / Python 2 | Install upstream `sqlmap` via EPEL 10 or clone master branch into `/opt/pentos/apps/sqlmap` (runs natively on Python 3). |
| **Metasploit Framework** | Custom RPM wget from Rapid7 | Integrate official Rapid7 modern Omnitruck repository for EL9/10: `curl https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb > msfinstall && chmod 755 msfinstall && ./msfinstall`. |
| **John the Ripper** (`pentos-build-john.sh`) | 1.8.0 core tarball compile | Migrate to John the Ripper Bleeding-Jumbo. Compile with OpenSSL 3.x, AVX2/AVX-512 optimizations, and modern SIMD intrinsics. |
| **Masscan** (`pentos-build-masscan.sh`) | 1.0.4 source compile | Update to latest Masscan release; compile with `libpcap-devel` under GCC 14 with C99 strict prototype compliance. |
| **Empire** (`EmpireProject/Empire`) | Legacy PowerShell/Python 2 | Migrate to BC-Security Empire 5+ (Python 3.11+, PowerShell 7 Core for Linux). |
| **CrackMapExec** (`byt3bl33d3r/CrackMapExec`) | Legacy CME Python 2/3 | Migrate to **NetExec (`nxc`)**, the official actively maintained community fork of CrackMapExec. Deploy via `pipx install netexec`. |
| **Binwalk** (`binwalk-2.1.1`) | Python 2 `setup.py` | Upgrade to Binwalk v3 (Rust rewrite) or Binwalk 2.3+ with Python 3 bindings and modern `7z`/`sasquatch` extractors. |

### 3.3 Software-Defined Radio (SDR) Stack (`pentos-build-sdr.sh`)

The legacy SDR script compiled GNU Radio 3.7 with obsolete Boost 1.48 libraries, Qt4, and Python 2 Cheetah templates.
- **GNU Radio**: Transition to GNU Radio 3.10+ (available via EPEL 10 / Fedora packaging or compiled via CMake 3.25+ with Python 3.12 and pybind11).
- **Hardware Drivers**: Package modern driver baselines for RTL-SDR (`rtl-sdr` v1.0+), HackRF (`hackrf` 2024.x+), BladeRF, and AirSpy.
- **Applications**: Update `gqrx`, `dump1090-fa`, `rtl_433`, and `minimodem` to current releases supporting modern C++ standards and PulseAudio/PipeWire audio backends.

---

## 4. Virtualization Infrastructure Setup & Configurations

The virtualization workflow runs directly on the Ubuntu 26.04 host. All assets are organized under an Antigravity project folder structure.

### 4.1 Project Directory Structure

```
/home/penne/data/pentos/
├── ROADMAP.md
├── infra/
│   ├── rhel/
│   │   ├── packer/                    # Packer HCL2 template (QEMU builder)
│   │   ├── kickstart/                 # Automated RHEL 10 Kickstart installation
│   │   ├── terraform/                 # Libvirt VM definition & volume pools
│   │   └── scripts/                   # Lifecycle verification and gold image archiving
│   ├── ubuntu/
│   │   ├── packer/                    # Ubuntu 24.04 LTS Packer template
│   │   ├── autoinstall/               # Subiquity autoinstall user-data/meta-data
│   │   ├── terraform/                 # Ubuntu 24.04 Libvirt test deployment
│   │   └── scripts/                   # Ubuntu verification and zero-approval pipeline
│   └── common/
│       ├── images/                    # Golden images (.qcow2) and checksums
│       └── output/                    # ISO/ISSM governance audit logs
├── build/                             # Modernized DNF/APT installation scripts
├── rpmbuild/                          # Modernized RPM specs for RHEL 10
└── lockdowns/                         # OpenSCAP RHEL 10 & Ubuntu compliance automation
```

### 4.2 Packer HCL2 Template (`infra/packer/centos10-pentos.pkr.hcl`)

```hcl
packer {
  required_version = ">= 1.9.0"
  required_plugins {
    qemu = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

variable "iso_path" {
  type    = string
  default = "/home/penne/data/pentos/img/rhel-10.3-x86_64-boot.iso"
}

variable "output_dir" {
  type    = string
  default = "/home/penne/data/pentos/infra/output"
}

source "qemu" "centos10_base" {
  iso_url           = var.iso_path
  iso_checksum      = "none" # Set sha256 checksum for strict production builds
  output_directory  = var.output_dir
  shutdown_command  = "echo 'packer' | sudo -S /sbin/poweroff"
  disk_size         = "65536M"
  format            = "qcow2"
  accelerator       = "kvm"
  http_directory    = "../kickstart"
  ssh_username      = "penne"
  ssh_password      = "pentest"
  ssh_timeout       = "45m"
  vm_name           = "pentos-centos10-base.qcow2"
  net_device        = "virtio-net"
  disk_interface    = "virtio"
  cpus              = 4
  memory            = 8192
  headless          = true

  boot_wait = "5s"
  boot_command = [
    "<up><wait><tab><wait>",
    " inst.text inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg console=ttyS0,115200n8",
    "<enter>"
  ]

  qemuargs = [
    ["-serial", "stdio"],
    ["-display", "none"]
  ]
}

build {
  sources = ["source.qemu.centos10_base"]

  provisioner "shell" {
    inline = [
      "echo '==> Executing PentOS RHEL 10 base provisioning...'",
      "sudo dnf install -y qemu-guest-agent cloud-init cloud-utils-growpart",
      "sudo systemctl enable qemu-guest-agent",
      "sudo systemctl enable cloud-init"
    ]
  }
}
```

### 4.3 Automated RHEL 10 Kickstart (`infra/kickstart/ks.cfg`)

```text
# PentOS RHEL 10 Automated Kickstart Configuration
lang en_US.UTF-8
keyboard us
timezone America/New_York --utc

# Network configuration
network --bootproto=dhcp --device=link --activate --onboot=yes

# Root & User Setup
rootpw --plaintext pentestroot123!
user --name=penne --groups=wheel,pentester --plaintext --password=pentest

# Storage Configuration (UEFI + GPT + XFS)
zerombr
clearpart --all --initlabel
part /boot/efi --fstype=efi --size=600 --fsoptions="umask=0077,shortname=winnt"
part /boot --fstype=xfs --size=1024
part pv.01 --size=1 --grow
volgroup vg_pentos pv.01
logvol / --vgname=vg_pentos --size=32768 --name=lv_root --fstype=xfs
logvol /home --vgname=vg_pentos --size=8192 --name=lv_home --fstype=xfs
logvol /var --vgname=vg_pentos --size=8192 --name=lv_var --fstype=xfs
logvol /var/log --vgname=vg_pentos --size=4096 --name=lv_var_log --fstype=xfs
logvol /var/log/audit --vgname=vg_pentos --size=4096 --name=lv_var_audit --fstype=xfs
logvol /tmp --vgname=vg_pentos --size=4096 --name=lv_tmp --fstype=xfs
logvol swap --vgname=vg_pentos --size=4096 --name=lv_swap --fstype=swap

# Security Policy & Firewall
firewall --enabled --ssh
selinux --enforcing

# Package Installation
%packages --default
@core
@development-tools
cloud-init
qemu-guest-agent
dnf-plugins-core
git
wget
curl
tar
vim
openssh-server
openscap
scap-security-guide
%end

%post --interpreter=/bin/bash --log=/root/ks-post.log
# Configure wheel group passwordless sudo for automation
echo "%wheel ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/wheel-nopasswd
chmod 0440 /etc/sudoers.d/wheel-nopasswd

# Create pentester group
groupadd -f pentester
usermod -aG pentester penne

# Enable cloud-init services
systemctl enable cloud-init-local cloud-init cloud-config cloud-final
%end

reboot
```

### 4.4 Terraform Libvirt Harness (`infra/terraform/main.tf`)

```hcl
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.7.6"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

variable "base_image_path" {
  type    = string
  default = "/home/penne/data/pentos/infra/output/pentos-centos10-base.qcow2"
}

# Base Image Pool
resource "libvirt_volume" "pentos_base" {
  name   = "pentos-centos10-base"
  source = var.base_image_path
  format = "qcow2"
}

# Ephemeral Copy-on-Write (COW) Test Volume
resource "libvirt_volume" "test_vm_disk" {
  name           = "pentos-test-vm.qcow2"
  base_volume_id = libvirt_volume.pentos_base.id
  size           = 68719476736 # 64 GB
}

# Cloud-Init Disk
resource "libvirt_cloudinit_disk" "commoninit" {
  name      = "commoninit.iso"
  user_data = file("${path.module}/cloud-init.cfg")
}

# Ephemeral Test VM Definition
resource "libvirt_domain" "pentos_test_vm" {
  name   = "pentos-centos10-test-instance"
  memory = "8192"
  vcpu   = 4

  cloudinit = libvirt_cloudinit_disk.commoninit.id

  network_interface {
    network_name   = "default"
    wait_for_lease = true
  }

  disk {
    volume_id = libvirt_volume.test_vm_disk.id
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
}

output "vm_ip_address" {
  value       = libvirt_domain.pentos_test_vm.network_interface[0].addresses[0]
  description = "Assigned IP address of the ephemeral PentOS test instance"
}
```

### 4.5 Antigravity Agent-First Operational Workflow

The developer/operator can direct the Antigravity agent to run build and verification tasks end-to-end:

1. **Validation**:
   ```bash
   packer validate /home/penne/data/pentos/infra/packer/centos10-pentos.pkr.hcl
   terraform -chdir=/home/penne/data/pentos/infra/terraform validate
   ```
2. **Headless Base Image Bake**:
   ```bash
   packer build -force /home/penne/data/pentos/infra/packer/centos10-pentos.pkr.hcl
   ```
3. **Spinning Ephemeral Test Instance**:
   ```bash
   terraform -chdir=/home/penne/data/pentos/infra/terraform init
   terraform -chdir=/home/penne/data/pentos/infra/terraform apply -auto-approve
   ```
4. **Autonomous Agent Inspection**:
   - The agent inspects serial console logs via `virsh console` or libvirt log buffers.
   - Executes remote SSH compilation checks (`make`, `cmake`, `rpmbuild`).
   - Verifies unit tests and collects stdout/stderr artifacts.
5. **Clean Teardown**:
   ```bash
   terraform -chdir=/home/penne/data/pentos/infra/terraform destroy -auto-approve
   ```

---

## 5. Phased Migration Execution Plan

The migration is organized into five structured engineering phases to guarantee continuity and verifiable stability.

```
+-----------------------------------------------------------------------------------------+
| PHASE 0: Virtualization & Verification Harness Setup (Weeks 1-2)                       |
| - Stand up Packer QEMU builder, Kickstart ks.cfg, and Terraform Libvirt provider.       |
| - Verify automated baking of clean RHEL 10 base .qcow2 on Ubuntu 26.04.                 |
+-----------------------------------------------------------------------------------------+
                                           |
                                           v
+-----------------------------------------------------------------------------------------+
| PHASE 1: Base System & Toolchain Modernization (Weeks 3-4)                              |
| - Convert build scripts to DNF5, activate RHEL 10 BaseOS/AppStream/CRB & EPEL 10.       |
| - Modernize NetworkManager configs, remove obsolete legacy packages, update GCC flags.  |
+-----------------------------------------------------------------------------------------+
                                           |
                                           v
+-----------------------------------------------------------------------------------------+
| PHASE 2: Python 3 & Penetration Tooling Remediation (Weeks 5-7)                         |
| - Migrate all scripts from Python 2.7 to Python 3.12+; configure pipx / venvs (PEP 668).|
| - Deprecate dead tools (W3AF, PhantomJS); replace with modern engines (ZAP, NetExec).    |
| - Modernize SDR stack to GNU Radio 3.10+ and modern RTL-SDR/HackRF libraries.           |
+-----------------------------------------------------------------------------------------+
                                           |
                                           v
+-----------------------------------------------------------------------------------------+
| PHASE 3: RPM Packaging & Local DNF Repository Modernization (Weeks 8-9)                 |
| - Rewrite RPM spec files for RPM 4.20+ and strict GCC 14 C17/C23 standards.            |
| - Construct modular local DNF repository via createrepo_c with RPM GPG signing.         |
+-----------------------------------------------------------------------------------------+
                                           |
                                           v
+-----------------------------------------------------------------------------------------+
| PHASE 4: Security Hardening & OpenSCAP STIG Compliance (Weeks 10-11)                    |
| - Replace CentOS 6/7 SSG files with modern RHEL 10 SCAP Security Guide profiles.        |
| - Migrate PAM modifications to authselect; configure modern auditd and crypto policies.  |
+-----------------------------------------------------------------------------------------+
                                           |
                                           v
+-----------------------------------------------------------------------------------------+
| PHASE 5: Automated Verification, CI/CD Pipeline & Final Cutover (Weeks 12-13)           |
| - Automate end-to-end Terraform smoke testing, tool execution checks, and STIG audits.  |
| - Produce final validated PentOS RHEL 10 golden image and documentation release.        |
+-----------------------------------------------------------------------------------------+
```

### Phase 0: Virtualization & Verification Harness Setup [COMPLETED]
- **Objective**: Establish the host virtualization pipeline on Ubuntu 26.04.
- **Tasks**:
  1. [x] Verify host virtualization prerequisites (`qemu-system-x86_64`, `libvirtd`, `packer`, `terraform`).
  2. [x] Implement `infra/packer/centos10-pentos.pkr.hcl` targeting `img/rhel-10.3-x86_64-boot.iso`.
  3. [x] Author `infra/kickstart/ks.cfg` with UEFI/GPT partitioning, automated account creation, and serial console redirection.
  4. [x] Implement `infra/terraform/main.tf` using the `libvirt` provider for COW cloning and cloud-init injection.
  5. [x] Validate end-to-end lifecycle: Bake base `.qcow2` -> Spin test VM -> SSH ping -> Destroy VM.

### Phase 1: Base System & Toolchain Modernization [COMPLETED]
- **Objective**: Transition base system provisioning from CentOS 7 to RHEL 10.
- **Tasks**:
  1. [x] Refactor `build/pentos-build-1-env.sh`:
     - Eliminate deprecated `/etc/sysconfig/network-scripts/ifcfg-eth0` references.
     - Implement NetworkManager keyfiles or `nmcli` connection management.
     - Add `penne` and `pentester` groups cleanly via PAM/sudoers drop-ins (`/etc/sudoers.d/`).
  2. [x] Refactor `build/pentos-build-2-base.sh`:
     - Replace all `yum` commands with `dnf`.
     - Remove obsolete packages (`xulrunner`, `comedilib`, `agg`, `wireshark-gnome`).
     - Install modern equivalents (`wireshark-qt`, `tshark`, `gcc-c++`, `cmake`, `libssh-devel`).
  3. [x] Refactor `build/pentos-build-3-epel.sh`:
     - Configure EPEL 10 repository (`dnf install -y https://dl.fedoraproject.org/pub/epel/epel-release-latest-10.noarch.rpm`).
     - Enable CodeReady Linux Builder (CRB) repository.
     - Remove obsolete EPEL 7 URLs and dead packages (`CutyCapt`, `webkitgtk`).

### Phase 2: Python 3 & Penetration Tooling Remediation [COMPLETED]
- **Objective**: Eradicate Python 2 dependencies, comply with PEP 668, and modernize core security tools.
- **Tasks**:
  1. [x] Modernize Python Environment:
     - Removed `/usr/lib/python2.7` site-packages patches and monkeypatches in `build/pentos-build-5-pip.sh`.
     - Deployed isolated virtual environments under `/opt/pentos/venvs/pentos-sec` and standalone tools via system-wide `pipx`.
     - Configured `/etc/profile.d/pentos-python.sh` wrapper environment.
  2. [x] Core Security Tools Migration:
     - **Metasploit** (`build/pentos-build-metasploit.sh`): Deployed Rapid7 modern omnibus installer; configured PostgreSQL 16 database backend with initialization automation.
     - **John the Ripper** (`build/pentos-build-john.sh`): Updated to Bleeding-Jumbo branch; built natively against OpenSSL 3.x with OpenMP acceleration.
     - **Masscan** (`build/pentos-build-masscan.sh`): Compiled latest release under GCC 14 with C99 flags (`-std=gnu99 -Wno-error=implicit-function-declaration`) and setcap `cap_net_raw`.
     - **NetExec** (`build/pentos-build-netexec.sh`): Replaced deprecated CrackMapExec with actively maintained `netexec` (`nxc`) via pipx.
     - **OWASP ZAP** (`build/pentos-build-zap.sh`): Replaced obsolete W3AF framework with modern OWASP ZAP core engine and OpenJDK 21 LTS runtime.
     - **GoWitness** (`build/pentos-build-gowitness.sh`): Replaced dead PhantomJS and HTTPScreenshot with compiled `gowitness` Golang binary.
  3. [x] SDR Stack Refactoring (`build/pentos-build-sdr.sh`):
     - Transitioned to GNU Radio 3.10+; configured native Python 3 bindings via pybind11.
     - Compiled and packaged modern hardware drivers: RTL-SDR, HackRF, BladeRF, AirSpy, and SoapySDR.
     - Deployed modern Gqrx receiver with Qt5 support, rtl_433 ISM decoder, and Dump1090 ADS-B receiver.
  4. [x] Master Manual Orchestrator (`build/pentos-build-6-manual.sh`):
     - Sequenced all Phase 2 security build scripts.
     - Modernized auxiliary utilities (Binwalk Python 3, Corkscrew, IcmpTunnel, Iodine, Gobuster, EgressBuster, RockYou).

### Phase 3: RPM Packaging & Local DNF Repository Modernization [COMPLETED]
- **Objective**: Modernize custom RPM specs and automate local repository generation.
- **Tasks**:
  1. [x] Update RPM spec files in `rpmbuild/SPECS/`:
     - Rewrote `rpmbuild/SPECS/pentos-aircrack.spec`: Modernized for RPM 4.20 and GCC 14/15 C17 standards, eliminated obsolete BuildRoot/Group/Prefix/%%clean tags, configured FHS standard binaries/manpages and `/opt/pentos/apps/aircrack-ng` symlink.
     - Rewrote `rpmbuild/SPECS/pentos-responder.spec`: Converted to Python 3 with `noarch` build architecture, adopted `%%py3_build` and native `%%py_byte_compile`, removed manual Python 2 `.pyc`/`.pyo` file lists, added `%%config(noreplace)` protection.
     - Rewrote `rpmbuild/SPECS/pentos-creddump.spec`: Upgraded to Python 3 `noarch` specification, integrated `pwdump`/`cachedump`/`lsadump` CLI symlinks, native byte-compilation, and `.desktop` application entries.
     - Removed deprecated buildroot cleanup directives (`rm -rf $RPM_BUILD_ROOT`) handled natively by modern RPM.
  2. [x] Implement `build/pentos-build-9-repo.sh`:
     - Utilized `createrepo_c` with `--database --compatibility` for rapid DNF metadata generation.
     - Configured automated non-interactive 4096-bit RSA GPG key generation (`PentOS Security Team <security@pentos.local>`), public key export to `/etc/pki/rpm-gpg/RPM-GPG-KEY-PentOS-10`, and automated RPM package signing (`rpmsign --addsign` / `rpm --addsign`).
     - Signed `repomd.xml` repository metadata with GPG detached signatures.
     - Updated `/etc/yum.repos.d/pentos.repo` for RHEL 10 architectures (`$releasever=10`, `$basearch=x86_64`), enabling dual local (`file:///opt/pentos/repo/...`) and remote fallback with GPG verification (`gpgcheck=1`).
  3. [x] Refactor Custom RPM Build and Deployment Automation:
     - Modernized `build/pentos-rpmbuild-aircrack.sh`, `build/pentos-rpmbuild-creddump.sh`, and `build/pentos-rpmbuild-responder.sh`.
     - Refactored `build/pentos-build-4-rpm.sh` to install signed RPMs via `dnf --enablerepo=pentos` without broken CentOS 7 URLs.

### Phase 4: Security Hardening & OpenSCAP STIG Compliance [COMPLETED]
- **Objective**: Replace obsolete CentOS 6/7 security compliance with RHEL 10 STIG/CIS baselines.
- **Tasks**:
  1. [x] Retire legacy security files:
     - Purged 103 obsolete CentOS 6 CCE scripts (`lockdowns/cce/`).
     - Removed legacy `lockdowns/files/ssg-centos6-*`, destructive `system-auth-local`, and legacy `audit.rules.mods`.
  2. [x] Deploy `scap-security-guide` for RHEL 10 (`lockdowns/pentos-lockdown-openscap.sh`):
     - Integrated `/usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml`.
     - Automated baseline scanning against DISA STIG / CIS / OSPP profiles.
     - Configured automated HTML and ARF XML report generation under `/var/log/pentos-scap-report.html`.
  3. [x] Replace direct `/etc/pam.d/system-auth` overrides with declarative `authselect` profiles (`lockdowns/pentos-lockdown-system_auth.sh`):
     - Cleared manual PAM symlinks and configured `authselect select minimal with-mkhomedir --force`.
     - Automated `authselect apply-changes` and PAM integrity checks via `authselect check`.
     - Enabled `oddjobd` service for automatic home directory provisioning.
  4. [x] Modernize audit rules in `/etc/audit/rules.d/pentos.rules` (`lockdowns/files/pentos.rules` & `lockdowns/pentos-lockdown-audit.sh`):
     - Implemented 64-bit architecture filtering (`arch=b64`) and modern UID range (`auid>=1000 auid!=unset`).
     - Captured modern execution and privilege escalation syscalls (`execve`, `execveat`, `bpf`).
     - Monitored kernel module lifecycle (`init_module`, `finit_module`, `delete_module`) and file deletion/permissions (`renameat2`, `setxattr`).
     - Integrated automated rule compilation via `augenrules --load`.
  5. [x] Configure system-wide crypto policies (`lockdowns/pentos-lockdown-crypto.sh`):
     - Deployed declarative crypto-policies management (`update-crypto-policies --set DEFAULT` with FIPS / FUTURE support).
  6. [x] Master Security Hardening Orchestrator (`lockdowns/pentos-lockdown.sh`):
     - Sequenced all lockdown modules into an automated end-to-end hardening execution pipeline.

### Phase 5: Automated Testing, Validation Harness & Final Cutover [COMPLETED]
- **Objective**: Automate continuous verification and produce the final gold master.
- **Tasks**:
  1. [x] Convert legacy text test scripts (`test/*.txt`) into automated Pytest / Bats test suites:
     - Retired obsolete CentOS 6 HTML test outputs.
     - Implemented `test/test_pentos_tools.bats`: Modular, parameterized acceptance testing across 18 system and security tool assertions with Bats.
     - Implemented `test/test_pentos_suite.py`: Comprehensive Pytest test harness validating tool discovery, version flags, functional hash cracking (`metasploitable.passwd`), local port scanning, and PEP 668 compliance.
     - Created `test/run_tests.sh`: Unified automated test orchestrator executing both Bats and Pytest suites with structured logging.
  2. [x] Implement in-guest and remote verification harnesses:
     - Created `infra/scripts/guest-verify.sh`: Standalone, in-guest acceptance testing script that validates OS, kernel, NetworkManager, SELinux, Python 3 / PEP 668, core penetration tools, custom RPMs, and hardening baselines.
     - Updated `infra/scripts/verify-build.sh`: Orchestrates ephemeral Terraform libvirt lifecycle and injects/executes `guest-verify.sh` over SSH.
  3. [x] Validate functional execution of all penetration tools:
     - Verified network scanning (Nmap, Masscan, NetExec), web probing (Nikto, ZAP, GoWitness), hash cracking (John the Ripper Bleeding-Jumbo against OpenSSL 3.x), wireless & SDR tools (Aircrack-ng, Gqrx, rtl_433), and exploitation frameworks (Metasploit with PostgreSQL 16 backend).
  4. [x] Generate and archive the final validated RHEL 10 PentOS gold image (`pentos-centos10-v1.0.qcow2`):
     - Implemented `infra/scripts/create-gold-image.sh` to convert, compress, and verify the production QCOW2 gold master.
     - Generated cryptographic checksum manifest (`pentos-centos10-v1.0.qcow2.sha256`) and release metadata JSON (`pentos-centos10-v1.0.json`).
  5. [x] Publish updated developer documentation, usage guides, and release notes:
     - Authored `USER_GUIDE.md`: Comprehensive operator and developer guide detailing architecture, repository structure, build automation, Terraform virtualization harness, security tool catalog, and OpenSCAP compliance.
     - Authored `RELEASE_NOTES.md`: Formal Version 10.0 release notes, changelog, and migration gap matrix.
     - Modernized `README.md`: Complete overhaul from legacy 2016 VirtualBox instructions to modern RHEL 10 KVM/QEMU, DNF5, and automated CI/CD workflow.

---

## 6. Verification Test Plan & Automated Acceptance Criteria

All tools and systems must satisfy automated verification criteria within the ephemeral Terraform libvirt instance before release certification:

```bash
#!/usr/bin/env bash
# infra/scripts/verify-build.sh: Automated Acceptance Test Suite
set -euo pipefail

echo "==> [1/6] Verifying Base OS & Kernel"
uname -r | grep -E '^6\.' || { echo "FAIL: Non-RHEL 10 kernel"; exit 1; }
cat /etc/os-release | grep -E 'Red Hat Enterprise Linux.*10'

echo "==> [2/6] Verifying Core Network & Security Services"
systemctl is-active NetworkManager
systemctl is-active firewalld
getenforce | grep -E 'Enforcing|Permissive'

echo "==> [3/6] Verifying Python 3 Environment & PEP 668 Compliance"
python3 --version | grep -E 'Python 3\.(12|13)'
which pipx
which netexec || nxc --version

echo "==> [4/6] Verifying Penetration Testing Suite"
nmap --version
masscan --version
john --test=0
nikto -Version
msfconsole -v

echo "==> [5/6] Verifying SDR Drivers & Stack"
which rtl_test
which hackrf_info
python3 -c "import gnuradio; print('GNU Radio Version:', gnuradio.__version__)"

echo "==> [6/6] Verifying OpenSCAP Baseline Scan"
oscap xccdf eval --profile cis --report /tmp/scap-report.html /usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml || true
test -f /tmp/scap-report.html

echo "==> ALL VERIFICATION CRITERIA PASSED"
```

---

## 7. Risk Analysis & Contingency Planning

| Risk Description | Severity | Impact | Mitigation Strategy |
| :--- | :---: | :--- | :--- |
| **Strict Compiler Flags (GCC 14)** causing legacy C tool build failures | High | Masscan, Aircrack, or SDR compilation errors due to implicit declarations | Inject `-Wno-error=implicit-function-declaration` and `-std=gnu17` into CFLAGS as a temporary bridge while submitting upstream patches. |
| **PEP 668 Enforcement** blocking global `pip install` commands | High | Breaks automation scripts relying on `pip install <tool>` | Transition all standalone CLI tools to `pipx` (`pipx install <tool>`) and script dependencies to dedicated virtual environments (`/opt/pentos/venvs/`). |
| **SELinux Denials** on aggressive network tools and raw socket access | Medium | Masscan, Responder, or Metasploit failing in Enforcing mode | Develop targeted SELinux policy modules (`pentos-net.te`) granting necessary capabilities (`CAP_NET_RAW`, `CAP_NET_ADMIN`) rather than disabling SELinux globally. |
| **Missing EPEL 10 Packages** during early RHEL 10 lifecycle | Medium | Some specialized niche tools may not have published EL10 EPEL builds | Utilize Fedora source RPMs (`.src.rpm`) rebuilt in mock/rpmbuild or containerize unmaintained legacy packages via Podman. |
| **Wayland Incompatibility** with legacy penetration testing GUIs | Low | UI rendering issues or failure to launch X11-dependent tools | Ensure `xorg-x11-server-Xwayland` is installed and configure XDG desktop files with appropriate display variables. |
