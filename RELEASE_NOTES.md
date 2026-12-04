# PentOS 10.0 Release Notes

**Release Date**: November 29, 2026  
**Base Platform**: Red Hat Enterprise Linux 10 (RHEL 10)  
**Host Environment**: Ubuntu 26.04 LTS (Resolute Support)  

---

## 1. Executive Summary

PentOS 10.0 represents a complete architectural reimagining of the PentOS penetration testing distribution. Migrating from the legacy, end-of-life CentOS 7 base to **Red Hat Enterprise Linux 10**, this release eradicates over a decade of technical debt, updates all core toolchains to modern enterprise standards, enforces PEP 668 compliance across all Python tooling, and introduces an agent-first automated virtualization and verification harness based on HashiCorp Packer, Kickstart, Terraform, and Libvirt.

---

## 2. Key Architectural Upgrades

### 2.1 Virtualization & Automated Baking Pipeline (Phase 0)
- **Packer QEMU Builder**: Automated headless installation booting official RHEL 10 ISOs via HTTP-hosted automated Kickstart (`infra/rhel/kickstart/ks.cfg`).
- **Terraform + Libvirt**: Declarative, ephemeral test VM management leveraging Copy-on-Write (COW) volume cloning on top of the `.qcow2` golden master.
- **Automated Lifecycle Harness**: `infra/rhel/scripts/verify-build.sh` automates prerequisite validation, image baking, ephemeral deployment, guest health probing, and teardown.

### 2.2 Base System & Package Management Modernization (Phase 1)
- **YUM -> DNF5**: Complete transition to modern DNF package management across all build scripts.
- **RHEL 10 Repositories**: Integrated RHEL 10 BaseOS, AppStream, and CodeReady Linux Builder (CRB).
- **EPEL 10 Integration**: Clean configuration of official EPEL 10 repositories, purging dead EPEL 7 URLs and obsolete CentOS mirrors.
- **Modern Networking**: Replaced deprecated `/etc/sysconfig/network-scripts/ifcfg-eth0` with NetworkManager keyfiles and `nmcli`.

### 2.3 Python 3 & Penetration Tooling Remediation (Phase 2)
- **Python 2 Eradication**: Completely purged legacy Python 2.7 dependencies, monkeypatches, and unversioned pip workarounds.
- **PEP 668 Compliance**: Implemented strict virtual environment isolation (`/opt/pentos/venvs/pentos-sec`) and system-wide `pipx` application sandboxing.
- **Metasploit Framework**: Deployed official Rapid7 omnibus installer backed by PostgreSQL 16 server.
- **John the Ripper**: Updated to Bleeding-Jumbo branch with native OpenSSL 3.x and OpenMP multi-threading.
- **Masscan**: Patched GCC 14 C99 compatibility flags (`-std=gnu99 -Wno-error=implicit-function-declaration`) and applied Linux raw socket capability (`cap_net_raw`).
- **NetExec**: Replaced unmaintained CrackMapExec with community-standard `netexec` (`nxc`).
- **OWASP ZAP**: Replaced dead Python 2.7 W3AF with the OWASP ZAP core engine running under OpenJDK 21 LTS.
- **GoWitness**: Replaced deprecated PhantomJS and HTTPScreenshot with compiled `gowitness` Golang binary.
- **SDR Overhaul**: Migrated from legacy GNU Radio 3.7 to GNU Radio 3.10+ with `pybind11` Python 3 bindings, and compiled modern drivers for RTL-SDR, HackRF, BladeRF, and AirSpy.

### 2.4 RPM Packaging & Local DNF Repository Modernization (Phase 3)
- **RPM 4.20 Compliance**: Rewrote custom RPM spec files (`pentos-aircrack.spec`, `pentos-responder.spec`, `pentos-creddump.spec`), eliminating obsolete `BuildRoot`, `Prefix`, and `%clean` directives.
- **createrepo_c**: Deployed modern high-performance repository metadata generation.
- **Automated GPG Signing**: Configured automated 4096-bit RSA GPG key generation (`PentOS Security Team`), public key export to `/etc/pki/rpm-gpg/RPM-GPG-KEY-PentOS-10`, and automated package signing via `rpmsign --addsign`.

### 2.5 Security Hardening & OpenSCAP Compliance (Phase 4)
- **Purged CentOS 6/7 CCE Legacy**: Retired 103 obsolete CCE scripts and deprecated SSG CentOS 6 data streams.
- **OpenSCAP RHEL 10 Datastream**: Integrated `/usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml` with automated CIS / DISA STIG profile evaluation.
- **Declarative PAM via Authselect**: Replaced destructive manual PAM overrides with declarative `authselect select minimal with-mkhomedir --force`.
- **Modern 64-bit Audit Rules**: Implemented `/etc/audit/rules.d/pentos.rules` capturing `execve`, `execveat`, `bpf`, `finit_module`, and `renameat2` with modern `auid>=1000` user filtering.
- **Declarative Crypto Policies**: Enforced centralized cryptographic baseline management via `update-crypto-policies --set DEFAULT`.

### 2.6 Automated Acceptance Testing & Gold Master Archival (Phase 5)
- **Pytest Suite**: Added `test/test_pentos_suite.py` validating toolchain availability, command execution, and functional hash cracking against test fixtures.
- **Bats Suite**: Added `test/test_pentos_tools.bats` validating guest OS configuration, network services, Python runtime, and compliance rules.
- **Golden Image Archival**: Generated `infra/common/images/pentos-centos10-v0.1.0.qcow2` with SHA-256 cryptographic manifest and release JSON metadata.

---

## 3. Migration Gap & Remediation Matrix

| Component | Legacy CentOS 7 Implementation | Modern PentOS RHEL 10 Implementation |
| :--- | :--- | :--- |
| **Kernel / OS** | Linux 3.10 (CentOS 7) | Linux 6.x (RHEL 10) |
| **Package Manager** | YUM 3.4.3 | DNF 5.x |
| **Python Stack** | Python 2.7 (Global site-packages hacks) | Python 3.12+ (PEP 668 venvs & pipx) |
| **Active Directory Testing** | CrackMapExec (byt3bl33d3r, unmaintained) | NetExec (`nxc`, actively maintained) |
| **Web Vulnerability Audit**| W3AF (Python 2.7, broken) | OWASP ZAP Core + Java 21 LTS |
| **Web Screenshots** | PhantomJS (archived) + HTTPScreenshot | GoWitness (Headless Chrome / Golang) |
| **SDR Engine** | GNU Radio 3.7 (Boost 1.48 / Python 2) | GNU Radio 3.10+ (pybind11 / Python 3) |
| **RPM Build System** | RPM 4.11 (`%clean`, `BuildRoot:`) | RPM 4.20+ (`%py3_build`, `%%py_byte_compile`) |
| **PAM Management** | Manual `/etc/pam.d/system-auth` symlink | Declarative `authselect minimal` |
| **Audit Subsystem** | `/etc/audit/audit.rules` (auid >= 500) | `/etc/audit/rules.d/pentos.rules` (auid >= 1000) |
| **SCAP Baselines** | SSG CentOS 6 data streams | SSG RHEL 10 CIS / DISA STIG datastreams |
| **Test Verification** | Manual terminal copy-paste (`test/*.txt`) | Automated Pytest + Bats test suites |
