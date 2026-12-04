# PentOS RHEL 10: Operator & Developer Guide

## 1. Overview & Architectural Stack

PentOS is an enterprise-grade penetration testing and security assessment operating system modernized for **Red Hat Enterprise Linux 10 (RHEL 10)**.

The deployment and testing harness employs an agent-first infrastructure stack:
- **Base Image Baking**: Packer QEMU builder booted with automated Kickstart (`ks.cfg`) on an Ubuntu 26.04 LTS host, outputting a hardened `.qcow2` gold master image.
- **VM Lifecycle Management**: Terraform with the `libvirt` provider spinning ephemeral test VMs via Copy-On-Write (COW) overlays with automated cloud-init provisioning.
- **Continuous Validation**: Automated Pytest and Bats test harnesses executing non-destructive acceptance checks inside ephemeral instances.

---

## 2. Directory Layout

```
pentos/
├── build/                 # Modernized RHEL 10 DNF & toolchain provisioning scripts
│   ├── pentos-build-1-env.sh         # NetworkManager keyfiles, groups, sudoers
│   ├── pentos-build-2-base.sh        # Core compilers, development headers, Wireshark-qt
│   ├── pentos-build-3-epel.sh        # EPEL 10 and CodeReady Linux Builder (CRB)
│   ├── pentos-build-4-rpm.sh         # Custom PentOS RPM package deployment
│   ├── pentos-build-5-pip.sh         # PEP 668 Python 3 venv and pipx tooling
│   ├── pentos-build-6-manual.sh      # Core security tools and standalone utilities
│   ├── pentos-build-9-repo.sh        # createrepo_c metadata and GPG RPM signing
│   ├── pentos-build-gowitness.sh     # GoWitness deployment
│   ├── pentos-build-john.sh          # Bleeding-Jumbo John the Ripper (OpenSSL 3.x)
│   ├── pentos-build-masscan.sh       # Masscan (GCC 14 C99 + cap_net_raw)
│   ├── pentos-build-metasploit.sh    # Rapid7 Omnibus Metasploit + PostgreSQL 16
│   ├── pentos-build-netexec.sh       # NetExec (CrackMapExec successor)
│   ├── pentos-build-sdr.sh           # GNU Radio 3.10+ and RTL-SDR/HackRF/BladeRF stack
│   ├── pentos-build-upgrades.sh      # 40 modern security tool upgrades (UPGRADES.md)
│   ├── pentos-build-approved-tools.sh# ISO/ISSM approval-governed tool installer
│   └── pentos-build-zap.sh           # OWASP ZAP core engine + OpenJDK 21 LTS
├── TOOL_APPROVALS.csv        # ISO/ISSM tool governance spreadsheet (approved,name,purpose,source)
├── TOOL_APPROVALS.md         # ISO/ISSM tool governance guide and complete catalog
├── UPGRADES.md               # 10-year security tooling gap analysis and recommendations
├── infra/                 # Virtualization and Infrastructure-as-Code pipeline
│   ├── rhel/              # RHEL 10 automation (Kickstart, Packer, Terraform, Scripts)
│   ├── ubuntu/            # Ubuntu 24.04 LTS automation (Autoinstall, Packer, Terraform, Scripts)
│   └── common/            # Shared output logs, scripts, and golden QCOW2 images
│       ├── images/        # Staged golden images (.qcow2) and checksums
│       └── output/        # ISO/ISSM governance audit logs
├── lockdowns/             # OpenSCAP STIG and security hardening scripts
│   ├── pentos-lockdown.sh            # Master hardening orchestrator
│   ├── pentos-lockdown-system_auth.sh# Declarative PAM via authselect
│   ├── pentos-lockdown-audit.sh      # Modern 64-bit auditd rules (augenrules)
│   ├── pentos-lockdown-crypto.sh     # Declarative crypto-policies (DEFAULT / FIPS)
│   ├── pentos-lockdown-openscap.sh   # OpenSCAP RHEL 10 datastream scanner
│   └── files/pentos.rules            # 64-bit audit rules template (execveat, bpf)
├── rpmbuild/              # Modern RPM 4.20+ specifications and build trees
│   └── SPECS/                        # pentos-aircrack.spec, pentos-responder.spec, etc.
└── test/                  # Automated verification test suites
    ├── run_tests.sh                  # Test runner entrypoint
    ├── test_pentos_suite.py          # Pytest functional and toolchain tests
    ├── test_pentos_tools.bats        # Bats acceptance and compliance tests
    ├── metasploitable.passwd         # Test fixture for hash cracking
    └── metasploitable.hash           # Test fixture hash values
```

---

## 3. Host Quickstart (Ubuntu 26.04)

Install all host virtualization, disk management, and validation tooling:
```bash
sudo ./linux-ubuntu-2604-install.sh
```

Verify host prerequisite status:
```bash
cat BUILD_TOOLS.md
```

---

## 4. Virtualization & Lifecycle Operations

### Step 1: Bake Base RHEL 10 Image with Packer
```bash
packer build -force \
  -var-file=infra/rhel/packer/variables.pkrvars.hcl \
  infra/rhel/packer/centos10-pentos.pkr.hcl
```

### Step 2: Spin Ephemeral Test Instance with Terraform
```bash
cd infra/rhel/terraform
terraform init
terraform apply -auto-approve
```

### Step 3: Automated In-Guest Verification
Run the end-to-end verification lifecycle:
```bash
./infra/rhel/scripts/verify-build.sh
```

### Step 4: Archive Final Gold Master Image
```bash
./infra/rhel/scripts/create-gold-image.sh
```
This generates:
- `infra/common/images/pentos-centos10-v0.1.0.qcow2`: Compressed gold image.
- `infra/common/images/pentos-centos10-v0.1.0.qcow2.sha256`: Cryptographic integrity manifest.
- `infra/common/images/pentos-centos10-v0.1.0.json`: Detailed release metadata.

---

## 5. Security Tooling Environments

| Tool Category | Modern Tool | Installation Path | Invocation Command |
| :--- | :--- | :--- | :--- |
| **Network Discovery** | Nmap 7.95+ | `/usr/bin/nmap` | `nmap <target>` |
| **Port Scanning** | Masscan (C99) | `/usr/local/bin/masscan` | `masscan <subnet>` |
| **Password Recovery** | John the Ripper Jumbo | `/opt/pentos/apps/john/run/john` | `john <hashfile>` |
| **Exploitation** | Metasploit Framework | `/opt/metasploit-framework/bin/` | `msfconsole` |
| **Active Directory** | NetExec (`nxc`) | `/usr/local/bin/nxc` (pipx) | `nxc smb <target>` |
| **Web Assessment** | OWASP ZAP Core | `/opt/pentos/apps/zap/zap.sh` | `zap` |
| **Web Reconnaissance**| GoWitness | `/usr/local/bin/gowitness` | `gowitness scan ...` |
| **Web Server Probing**| Nikto | `/usr/bin/nikto` | `nikto -h <target>` |
| **Traffic Analysis** | Wireshark Qt / TShark | `/usr/bin/wireshark`, `/usr/bin/tshark` | `tshark -i eth0` |
| **Wireless Security** | Aircrack-ng 1.7+ | `/usr/bin/aircrack-ng` | `aircrack-ng` |
| **SDR Reception** | RTL-SDR / HackRF / Gqrx | `/usr/local/bin/` | `rtl_test`, `hackrf_info` |
| **Python Tooling** | PentOS Security Venv | `/opt/pentos/venvs/pentos-sec/` | `pentos-py`, `pentos-pip` |
| **AD & Kerberos** | Impacket, Certipy, Coercer | `/usr/local/bin/` | `secretsdump.py`, `certipy`, `coercer` |
| **Modern Web Fuzzing** | Nuclei, ffuf, feroxbuster | `/usr/local/bin/` | `nuclei`, `ffuf`, `feroxbuster` |
| **Recon & Probing** | httpx, Subfinder, Katana | `/usr/local/bin/` | `httpx`, `subfinder`, `katana` |
| **Tunneling & Pivoting** | Ligolo-ng, Chisel | `/usr/local/bin/` | `ligolo-proxy`, `chisel` |
| **Cloud & Secret Auditing** | Pacu, TruffleHog, Trivy | `/usr/local/bin/` | `pacu`, `trufflehog`, `trivy` |
| **Reverse Engineering** | Ghidra, GEF, Radare2 | `/opt/pentos/apps/`, `/usr/local/bin/` | `ghidra`, `gdb`, `r2` |

---

## 6. Running Test Suites

Execute all automated unit and acceptance tests:
```bash
./test/run_tests.sh
```

Or execute suites individually:
```bash
pytest -v test/test_pentos_suite.py
bats -p test/test_pentos_tools.bats
```

---

## 7. OpenSCAP Security Compliance & STIG Baselines

Run the full security compliance audit:
```bash
sudo ./lockdowns/pentos-lockdown.sh
```

View the generated HTML report:
```bash
firefox /var/log/pentos-scap-report.html
```

---

## 8. Selecting Software Packages & ISO/ISSM Tool Governance

PentOS supports declarative package selection at both the **security tool** level and the **base OS/desktop** level:

### 8.1 Security Tool Selection (`TOOL_APPROVALS.csv`)
In regulated and high-assurance environments, an ISO/ISSM can review and authorize all 107 security tools via `TOOL_APPROVALS.csv`:

1. Review and toggle `approved` (`YES`/`NO`) in `TOOL_APPROVALS.csv`:
   - Columns: `approved,name,tactic,purpose,source`
2. Run the selective installation engine for your target OS:
   ```bash
   # CentOS 10
   ./build/pentos-build-approved-tools.sh [optional/path/to/manifest.csv]

   # Ubuntu 24.04 LTS
   ./build/pentos-ubuntu-build-approved-tools.sh [optional/path/to/manifest.csv]
   ```
3. Audit execution results:
   ```bash
   # CentOS 10
   cat infra/common/output/tool-approval-audit.log

   # Ubuntu 24.04 LTS
   cat infra/common/output/tool-approval-audit-ubuntu.log
   ```
See [TOOL_APPROVALS.md](TOOL_APPROVALS.md) for full governance procedures and the complete tool catalog.

### 8.2 Base OS, Desktop & Live Installer Packages
- **CentOS 10**: Edit `%packages` in `infra/rhel/kickstart/ks.cfg` (desktop environment, Anaconda, OpenSCAP, UEFI/Secure Boot) and provisioning hooks in `infra/rhel/packer/centos10-pentos.pkr.hcl` / `infra/rhel/scripts/build-live-iso-rhel.sh`.
- **Ubuntu 24.04 LTS**: Edit `packages:` in `infra/ubuntu/autoinstall/user-data`, provisioning hooks in `infra/ubuntu/packer/ubuntu2404-pentos.pkr.hcl` / `infra/ubuntu/scripts/build-live-iso-ubuntu.sh`, and post-install Live package removal in `infra/ubuntu/live/calamares/packages.conf`.
- **Docker Containers**: Edit `Dockerfile.centos10` or `Dockerfile.ubuntu2404`.

---

## 9. Docker Container Deployment (Golden Image Mirror)

PentOS provides an enterprise Docker container environment mirroring the full RHEL 10 golden master VM, including the `penne` operator user (UID 1000 / GID 1001), `/opt/pentos/` filesystem layout, PEP 668 Python virtual environments, system-wide pipx isolation, compiled penetration tools, and ISO/ISSM governance manifests.

### 9.1 Building the Container Image

PentOS provides all-in-one container build and automated verification pipelines via [`docker-build-rhel.sh`](file:///home/penne/data/pentos/docker-build-rhel.sh) and [`docker-build-ubuntu.sh`](file:///home/penne/data/pentos/docker-build-ubuntu.sh). These build the respective flavor and verify it against all test suites in a single command (requiring only one operator approval):

```bash
# RHEL 10 container build & verification
./docker-build-rhel.sh

# Ubuntu 24.04 container build & verification
./docker-build-ubuntu.sh

# Build with a custom image tag
./docker-build-rhel.sh --tag pentos-centos10:10.0-rc1

# Fast build skipping post-build verification tests
./docker-build-rhel.sh --skip-test

# Force clean build without Docker layer caching
./docker-build-rhel.sh --no-cache
```

Alternatively, invoke standard `docker build` directly:

```bash
docker build -f Dockerfile.centos10 -t pentos-centos10:latest .
docker build -f Dockerfile.ubuntu2404 -t pentos-ubuntu2404:latest .
```

### 9.2 Running with Docker CLI

For full penetration testing capability (raw sockets for Masscan/Nmap, ptrace debugging, host networking):

```bash
docker run --rm -it \
  --net=host \
  --cap-add=NET_RAW \
  --cap-add=NET_ADMIN \
  --cap-add=SYS_PTRACE \
  --security-opt seccomp=unconfined \
  -v $(pwd)/workspace:/home/penne/workspace:z \
  pentos:latest
```

### 9.3 Orchestration via Docker Compose

Run using [`docker-compose.yml`](file:///home/penne/data/pentos/docker-compose.yml):

```bash
# Build and start interactive container session
docker compose run --rm pentos

# Or start daemonized service
docker compose up -d
docker compose exec pentos bash
```

### 9.4 In-Container Verification Test Suites

Validate complete toolchain and functional integrity directly inside the container:

```bash
# Run complete verification harness (Pytest + Bats)
docker run --rm -e TERM=xterm pentos:latest /opt/pentos/test/run_tests.sh

# Run individual Pytest suite
docker run --rm pentos:latest /opt/pentos/venvs/pentos-sec/bin/pytest -v /opt/pentos/test/test_pentos_suite.py

# Run individual Bats suite
docker run --rm -e TERM=xterm pentos:latest bats /opt/pentos/test/test_pentos_tools.bats
```

---

## 10. DW PLAYBOOK Updates

### 10.1 Alignment with Dark Wolf Vulnerability Assessment Plays

PentOS has been audited and fully synchronized with the Dark Wolf Vulnerability Assessment Playbook documented in [`docs/install/DW_Plays_VA - DW_Plays_VA.csv`](file:///home/penne/data/pentos/docs/install/DW_Plays_VA%20-%20DW_Plays_VA.csv). 

The playbook spans **53 tactical plays** (`DW0001` through `DW0079`) covering:
- **Web Application & Services Discovery** (`DW0001`–`DW0018`)
- **Web Application Exploitation** (`DW0019`–`DW0040`)
- **Network Configuration Discovery** (`DW0041`–`DW0054`)
- **Host Environment & Configuration Discovery** (`DW0055`–`DW0069`)
- **Lateral Movement, Pivoting & Social Engineering** (`DW0070`–`DW0079`)

All **35 unique tools** referenced throughout the Dark Wolf Plays are 100% incorporated into PentOS either via ISO/ISSM governance manifests ([`TOOL_APPROVALS.csv`](file:///home/penne/data/pentos/TOOL_APPROVALS.csv)), base operating system packages, or modernized high-performance equivalents.

---

### 10.2 Dedicated DW Playbook Governance Additions

To establish strict 1:1 governance and automated deployment under [`build/pentos-build-approved-tools.sh`](file:///home/penne/data/pentos/build/pentos-build-approved-tools.sh), the following specialized tools have been officially registered in the PentOS Tool Approval Catalog:

| Tool Identifier | MITRE ATT&CK Tactics | Upstream Source | Primary DW Play References | Operational Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `openvas` | Discovery; Initial Access | https://github.com/greenbone/openvas-scanner | `DW0042`, `DW0045` | Enterprise network vulnerability scanner and vulnerability management suite |
| `wpscan` | Discovery; Initial Access; Reconnaissance | https://github.com/wpscanteam/wpscan | `DW0019`–`DW0024` | WordPress blackbox security scanner for themes, plugins, and core vulnerabilities |
| `dnsrecon` | Reconnaissance; Discovery | https://github.com/darkoperator/dnsrecon | `DW0044` | Advanced DNS enumeration, zone transfer verification, and cache snooping |
| `dnsenum` | Reconnaissance; Discovery | https://github.com/fwaeytens/dnsenum | `DW0044` | Multithreaded DNS domain enumeration and reverse lookups |
| `recon-ng` | Reconnaissance; Discovery | https://github.com/lanmaster53/recon-ng | `DW0070` | Modular web reconnaissance and open-source intelligence (OSINT) framework |
| `setoolkit` | Initial Access; Resource Development; Execution | https://github.com/trustedsec/social-engineer-toolkit | `DW0070` | Social-Engineer Toolkit (SET) for authorized human interaction and credential harvesting |
| `newman` | Discovery; Collection | https://github.com/postmanlabs/newman | `DW0003`–`DW0040` (30 plays) | Postman collection CLI runner for headless API security testing and parameter manipulation |

---

### 10.3 Legacy Tool Modernization & Command Mapping

Several Dark Wolf Plays reference legacy or unmaintained utilities originally developed over a decade ago. PentOS deploys modern, active, high-throughput alternatives that execute the exact objectives of each play with significantly higher speed and reliability:

#### 1. DirBuster → Modern Go/Rust Web Fuzzers (`ffuf`, `gobuster`, `feroxbuster`, `katana`)
- **DW Play Context**: `DW0003`, `DW0005`, `DW0006`, `DW0007`, `DW0010`, `DW0037`, `DW0038` (Directory/file discovery, entry point mapping, path traversal).
- **PentOS Modern Replacement**:
  ```bash
  # High-speed recursive directory fuzzing with SecLists
  ffuf -u http://<target>/FUZZ -w /usr/share/wordlists/seclists/Discovery/Web-Content/raft-medium-directories.txt -mc 200,301,302,403
  
  # Or via feroxbuster (multi-threaded Rust crawler)
  feroxbuster -u http://<target> -w /usr/share/wordlists/seclists/Discovery/Web-Content/common.txt
  ```

#### 2. Unicornscan → Modern Asynchronous Port Scanners (`masscan`, `rustscan`, `nmap`)
- **DW Play Context**: `DW0002`, `DW0004`, `DW0006`, `DW0008`, `DW0009`, `DW0011`, `DW0043`, `DW0046` (Fast UDP/TCP port enumeration).
- **PentOS Modern Replacement**:
  ```bash
  # Internet-scale asynchronous TCP port scan
  masscan -p1-65535 <target-ip> --rate 1000 -e eth0
  
  # Fast port discovery piped directly into Nmap service analysis
  rustscan -a <target-ip> -- -sC -sV -oA target-scan
  ```

#### 3. enum4linux → Modern Active Directory & SMB Toolset (`netexec`, `smbmap`, `impacket`)
- **DW Play Context**: `DW0048` (SMB/NetBIOS enumeration and share identification).
- **PentOS Modern Replacement**:
  ```bash
  # Enumerate SMB shares, users, and password policies
  netexec smb <target-ip> --shares --users --pass-pol
  
  # Recursive read/write SMB permission audit
  smbmap -H <target-ip> -u "guest" -p "" -R
  ```

#### 4. linuxprivchecker → Modern Linux Privilege Audit Suites (`peass-ng`, `pspy`, `unix-privesc-check`)
- **DW Play Context**: `DW0056` (System Information and Privilege Escalation Vector Discovery).
- **PentOS Modern Replacement**:
  ```bash
  # Automated privilege escalation vector discovery
  /opt/pentos/payloads/peass/linpeas.sh
  
  # Real-time unprivileged process snooping (detecting cron jobs & arguments)
  /usr/local/bin/pspy -p -i 1000
  ```

---

### 10.4 Web OSINT & Base Utilities in DW Plays

| DW Play Utility | Deployment in PentOS | Usage Context |
| :--- | :--- | :--- |
| **Browser Developer Tools** | Built into Firefox Developer Suite (`firefox`) / Chromium | F12 inspection for DOM XSS, cookie analysis, CSP auditing, and WebSocket traffic |
| **Postman / newman** | GUI Postman / Headless CLI runner `newman` | API request manipulation, JWT header tampering, and REST parameter fuzzing |
| **Shodan / GHDB** | Firefox browser, Shodan CLI/API, Exploit-DB (`searchsploit`) | Public information disclosure and internet-facing service footprinting (`DW0001`, `DW0041`) |
| **Core Clients (`curl`, `wget`, `ssh`, `scp`, `tftp`)** | Pre-installed base packages with enhanced scripting aliases | File transfer, session probing, HTTP header interrogation, and network pivoting |
| **Sniffers (`wireshark`, `tshark`, `tcpdump`)** | Built with `cap_net_raw` / `cap_net_admin` permissions | Network traffic capture and credential sniffing (`DW0079`) |
