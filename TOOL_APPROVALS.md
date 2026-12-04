# PentOS Tool Approval & Governance Framework (ISO/ISSM Review)

## 1. Executive Purpose & Governance Model

In high-assurance, defense, and enterprise environments, penetration testing operating systems cannot deploy arbitrary unvetted software. An **Information System Owner (ISO)** or **Information System Security Manager (ISSM)** must review, authorize, or reject every offensive and defensive tool deployed onto the operating system.

PentOS provides a declarative, auditable tool governance pipeline:
1. **The Tool Approval Manifest ([TOOL_APPROVALS.csv](file:///home/penne/data/pentos/TOOL_APPROVALS.csv))**: A standard spreadsheet containing every available tool, its tactical security purpose, its official upstream source, and its authorization flag.
2. **The Approval-Governed Build Engine ([pentos-build-approved-tools.sh](file:///home/penne/data/pentos/build/pentos-build-approved-tools.sh))**: A build script that parses the spreadsheet and **only installs tools explicitly approved** by the ISO/ISSM.
3. **Cryptographic & Execution Audit Logging**: Every build produces an immutable audit record at `infra/common/output/tool-approval-audit.log` proving which tools were accepted or rejected.

---

## 2. Spreadsheet Format & Columns

The spreadsheet [TOOL_APPROVALS.csv](file:///home/penne/data/pentos/TOOL_APPROVALS.csv) complies with RFC 4180 standard CSV formatting and is directly editable in Microsoft Excel, LibreOffice Calc, or Google Sheets.

### Column Definitions
| Column Header | Description | Permitted Values | Example |
| :--- | :--- | :--- | :--- |
| `approved` | Authorization decision by the ISO/ISSM | `YES`, `TRUE` (Approved) / `NO`, `FALSE` (Rejected) | `YES` |
| `name` | Tool binary / identifier in the PentOS build system | Standard identifier | `nuclei` |
| `tactic` | MITRE ATT&CK Enterprise Tactics (v20.1; max 3 separated by `;`) | Valid ATT&CK tactics | `Execution; Initial Access; Lateral Movement` |
| `purpose` | Clear justification of the tool's operational purpose | Free text description | `"Fast, template-driven vulnerability scanner"` |
| `source` | Upstream official project URL or repository | Valid HTTPS URL | `https://github.com/projectdiscovery/nuclei` |

---

## 3. How to Review and Build

### Step 1: ISO/ISSM Spreadsheet Review
Open [TOOL_APPROVALS.csv](file:///home/penne/data/pentos/TOOL_APPROVALS.csv) in your preferred spreadsheet editor. Review each tool's **purpose** and **source**.

- To **accept** a tool: Ensure the `approved` column is set to `YES`.
- To **reject** a tool: Change the `approved` column to `NO` (or `REJECTED`).

Save the file as `TOOL_APPROVALS.csv`.

### Step 2: Execute Approval-Governed Build
Run the automated installation script for your target OS, pointing to the approved spreadsheet:

```bash
# CentOS 10 (default manifest: TOOL_APPROVALS.csv)
./build/pentos-build-approved-tools.sh
# Or with a custom/dated audit manifest:
./build/pentos-build-approved-tools.sh /path/to/my_approved_manifest.csv

# Ubuntu 24.04 LTS (default manifest: TOOL_APPROVALS.csv)
./build/pentos-ubuntu-build-approved-tools.sh
# Or with a custom/dated audit manifest:
./build/pentos-ubuntu-build-approved-tools.sh /path/to/my_approved_manifest.csv
```

### Step 3: Inspect the Generated Audit Trail
Review the final compliance log:
```bash
# CentOS 10
cat infra/common/output/tool-approval-audit.log

# Ubuntu 24.04 LTS
cat infra/common/output/tool-approval-audit-ubuntu.log
```

> **Base OS & Desktop Packages**: `TOOL_APPROVALS.csv` governs the 107 security/penetration testing tools. To customize underlying OS or desktop packages before baking golden images, edit `infra/rhel/kickstart/ks.cfg` (CentOS 10) or `infra/ubuntu/autoinstall/user-data` (Ubuntu 24.04).

Example audit output:
```text
======================================================================
PentOS RHEL 10 Tool Approval & Installation Audit Log
Execution Date: 2026-11-30T01:47:05Z
Manifest: TOOL_APPROVALS.csv
Operator: penne
======================================================================
STATUS       | TOOL NAME            | PURPOSE / DESCRIPTION
----------------------------------------------------------------------
APPROVED     | nmap                 | Network discovery, service interrogation, and OS detection scanner
APPROVED     | masscan              | Asynchronous, high-speed Internet-scale TCP port scanner
REJECTED     | havoc                | Modern post-exploitation command and control framework with C/ASM Demon
APPROVED     | nuclei               | Fast, template-driven vulnerability and zero-day exposure scanner in Go
----------------------------------------------------------------------
Summary: Total=76, Approved=75, Rejected=1
======================================================================
```

---

## 4. Current Tool Inventory Catalog

The following is the complete catalog of 107 security tools currently registered in [TOOL_APPROVALS.csv](file:///home/penne/data/pentos/TOOL_APPROVALS.csv) with multi-tactic MITRE ATT&CK v20.1 classifications (maximum of three tactics per tool):

| Default Status | Tool Name | MITRE ATT&CK Tactics | Operational Purpose | Upstream Source |
| :---: | :--- | :--- | :--- | :--- |
| **YES** | `nmap` | Discovery; Reconnaissance | Network discovery, service interrogation, and OS detection scanner | https://nmap.org |
| **YES** | `masscan` | Discovery; Reconnaissance | Asynchronous, high-speed Internet-scale TCP port scanner | https://github.com/robertdavidgraham/masscan |
| **YES** | `john` | Credential Access; Resource Development | Password hash recovery tool (Bleeding-Jumbo edition with OpenSSL 3.x) | https://github.com/openwall/john |
| **YES** | `metasploit` | Execution; Initial Access; Lateral Movement | Penetration testing and exploit execution framework with PostgreSQL 16 backend | https://github.com/rapid7/metasploit-framework |
| **YES** | `netexec` | Discovery; Lateral Movement; Credential Access | Active Directory network exploitation, share enumeration, and credential validation | https://github.com/Pennyw0rth/NetExec |
| **YES** | `zap` | Discovery; Initial Access; Collection | OWASP Zed Attack Proxy core engine for web application vulnerability assessment | https://github.com/zaproxy/zaproxy |
| **YES** | `gowitness` | Reconnaissance; Discovery; Collection | Headless web screenshot utility and visual reconnaissance engine in Go | https://github.com/sensepost/gowitness |
| **YES** | `nikto` | Discovery; Initial Access | Web server security scanner for dangerous files, outdated servers, and CGIs | https://github.com/sullo/nikto |
| **YES** | `wireshark` | Collection; Discovery; Credential Access | Graphical network protocol analyzer and interactive packet inspection tool | https://www.wireshark.org |
| **YES** | `tshark` | Collection; Discovery; Credential Access | Terminal-based network packet capture and deep inspection utility | https://www.wireshark.org |
| **YES** | `aircrack-ng` | Credential Access; Collection; Initial Access | 802.11 wireless network security assessment and WPA/WPA2 capture suite | https://github.com/aircrack-ng/aircrack-ng |
| **YES** | `responder` | Credential Access; Lateral Movement; Collection | LLMNR, NBT-NS, and mDNS poisoner with rogue authentication server | https://github.com/SpiderLabs/Responder |
| **YES** | `creddump` | Credential Access | Windows SAM, SECURITY, and LSA secrets offline credential dumper | https://github.com/moyix/creddump |
| **YES** | `binwalk` | Discovery; Collection; Resource Development | Firmware analysis, signature extraction, and embedded file carver | https://github.com/ReFirmLabs/binwalk |
| **YES** | `corkscrew` | Command and Control; Exfiltration | SSH client tunneling utility over standard HTTP proxies | https://github.com/elia/corkscrew |
| **YES** | `icmptunnel` | Command and Control; Exfiltration; Stealth | Layer 3 IP over ICMP encapsulated point-to-point network tunnel | https://github.com/jamesbarlow/icmptunnel |
| **YES** | `iodine` | Command and Control; Exfiltration | IPv4 traffic encapsulation over DNS queries for restricted egress | https://github.com/yarrick/iodine |
| **YES** | `gobuster` | Discovery | High-speed URI, DNS, and VHost brute-forcing tool written in Go | https://github.com/OJ/gobuster |
| **YES** | `hydra` | Credential Access; Initial Access | Parallelized network login brute-forcing tool supporting multiple protocols | https://github.com/vanhauser-thc/thc-hydra |
| **YES** | `sqlmap` | Initial Access; Discovery; Credential Access | Automated SQL injection vulnerability detection and database takeover engine | https://github.com/sqlmapproject/sqlmap |
| **YES** | `socat` | Command and Control; Lateral Movement; Execution | Bidirectional multipurpose data relay and socket forwarding utility | http://www.dest-unreach.org/socat/ |
| **YES** | `netcat` | Command and Control; Lateral Movement; Execution | Arbitrary TCP and UDP network connection and listener utility | https://nc110.sourceforge.io/ |
| **YES** | `tcpdump` | Collection; Discovery; Credential Access | Command-line packet sniffer and network traffic capture utility | https://www.tcpdump.org |
| **YES** | `proxychains-ng` | Command and Control; Stealth; Lateral Movement | TCP connection dynamic proxy router via SOCKS4/5 and HTTP proxies | https://github.com/rofl0r/proxychains-ng |
| **YES** | `rockyou` | Resource Development; Credential Access | Standard dictionary baseline for password recovery and dictionary attacks | https://github.com/brannondorsey/naive-hashcat |
| **YES** | `gnuradio` | Collection; Resource Development | Open-source software-defined radio toolkit and signal processing framework | https://github.com/gnuradio/gnuradio |
| **YES** | `rtl-sdr` | Collection | Host utilities and driver software for RTL2832U SDR receivers | https://osmocom.org/projects/rtl-sdr/wiki |
| **YES** | `hackrf` | Collection; Initial Access; Resource Development | Host utilities and firmware tools for HackRF One 1MHz-6GHz SDR transceiver | https://github.com/greatscottgadgets/hackrf |
| **YES** | `bladerf` | Collection; Initial Access; Resource Development | Host utilities and FPGA management for BladeRF USB 3.0 SDR transceiver | https://github.com/Nuand/bladeRF |
| **YES** | `airspy` | Collection | Host utilities and driver software for AirSpy SDR receivers | https://github.com/airspy/airspyone_host |
| **YES** | `soapysdr` | Collection | Vendor-neutral SDR hardware abstraction and driver library | https://github.com/pothosware/SoapySDR |
| **YES** | `gqrx` | Collection | Interactive software defined radio receiver GUI powered by GNU Radio and Qt | https://github.com/gqrx-sdr/gqrx |
| **YES** | `rtl_433` | Collection; Discovery | Generic 433.92 MHz and ISM band wireless sensor telemetry decoder | https://github.com/merbanan/rtl_433 |
| **YES** | `dump1090` | Collection; Discovery | Mode S and ADS-B aircraft tracking demodulator and telemetry decoder | https://github.com/flightaware/dump1090 |
| **YES** | `bloodhound` | Discovery; Lateral Movement; Privilege Escalation | Active Directory and Azure/Entra ID graph attack path analysis engine | https://github.com/SpecterOps/BloodHound |
| **YES** | `impacket` | Lateral Movement; Credential Access; Execution | Windows and Active Directory network protocol toolkit and standalone CLI tools | https://github.com/fortra/impacket |
| **YES** | `certipy` | Credential Access; Privilege Escalation; Lateral Movement | Active Directory Certificate Services (AD CS) enumeration and exploitation | https://github.com/ly4k/Certipy |
| **YES** | `coercer` | Lateral Movement; Credential Access | Automated Windows authentication coercion via MSRPC interfaces | https://github.com/p0dalirius/Coercer |
| **YES** | `kerbrute` | Credential Access; Discovery; Initial Access | High-speed Kerberos user enumeration and password spraying utility in Go | https://github.com/ropnop/kerbrute |
| **YES** | `evil-winrm` | Lateral Movement; Execution; Persistence | Windows Remote Management (WinRM) exploitation and post-compromise shell | https://github.com/Hackplayers/evil-winrm |
| **YES** | `pkinittools` | Credential Access; Privilege Escalation; Persistence | Kerberos PKINIT ticket manipulation and certificate credential forging | https://github.com/dirkjanm/PKINITtools |
| **YES** | `nuclei` | Discovery; Initial Access | Fast, template-driven vulnerability and zero-day exposure scanner in Go | https://github.com/projectdiscovery/nuclei |
| **YES** | `ffuf` | Discovery | High-performance web content, directory, and parameter fuzzer in Go | https://github.com/ffuf/ffuf |
| **YES** | `feroxbuster` | Discovery | Recursive, fast content and directory discovery tool in Rust | https://github.com/epi052/feroxbuster |
| **YES** | `httpx` | Discovery | Multi-purpose HTTP probing, status checking, and fingerprinting engine | https://github.com/projectdiscovery/httpx |
| **YES** | `subfinder` | Reconnaissance; Discovery | Passive subdomain reconnaissance tool aggregating passive intelligence | https://github.com/projectdiscovery/subfinder |
| **YES** | `katana` | Discovery | Next-generation web crawler with headless DOM rendering and API spidering | https://github.com/projectdiscovery/katana |
| **YES** | `arjun` | Discovery | HTTP parameter discovery suite detecting hidden GET/POST/JSON parameters | https://github.com/s0md3v/Arjun |
| **YES** | `kiterunner` | Discovery | Context-aware REST and OpenAPI directory and endpoint brute-forcer in Go | https://github.com/assetnote/kiterunner |
| **YES** | `mitmproxy` | Collection; Discovery; Defense Impairment | Interactive SSL/TLS-capable intercepting HTTP proxy and scripting engine | https://github.com/mitmproxy/mitmproxy |
| **YES** | `caido` | Collection; Discovery | Lightweight, high-performance web security proxy built in Rust | https://caido.io |
| **YES** | `jwt-tool` | Credential Access; Defense Impairment; Initial Access | JSON Web Token validation, forging, and algorithmic vulnerability scanner | https://github.com/ticarpi/jwt_tool |
| **YES** | `ligolo-ng` | Command and Control; Lateral Movement | Layer 3 TUN-interface network tunneling and reverse pivoting framework | https://github.com/tnpitsecurity/ligolo-ng |
| **YES** | `chisel` | Command and Control; Lateral Movement; Exfiltration | Fast TCP/UDP tunnel over HTTP secured via SSH in a single Go binary | https://github.com/jpillora/chisel |
| **YES** | `peass-ng` | Privilege Escalation; Discovery; Credential Access | Privilege Escalation Awesome Scripts Suite (LinPEAS/WinPEAS) | https://github.com/peass-ng/PEASS-ng |
| **YES** | `sliver` | Command and Control; Execution; Persistence | Cross-platform adversary emulation and command-and-control framework in Go | https://github.com/BishopFox/sliver |
| **YES** | `havoc` | Command and Control; Execution; Stealth | Modern post-exploitation command and control framework with C/ASM Demon | https://github.com/HavocFramework/Havoc |
| **YES** | `pypykatz` | Credential Access; Privilege Escalation | Pure-Python implementation of Mimikatz for offline memory dump parsing | https://github.com/skelsec/pypykatz |
| **YES** | `pacu` | Discovery; Privilege Escalation; Lateral Movement | Modular AWS cloud security assessment and exploitation framework | https://github.com/RhinoSecurityLabs/pacu |
| **YES** | `trufflehog` | Credential Access; Discovery | High-entropy secret and credential scanner with real-time API validation | https://github.com/trufflesecurity/trufflehog |
| **YES** | `gitleaks` | Credential Access; Discovery | Fast SAST scanner for detecting hardcoded secrets in Git repositories | https://github.com/gitleaks/gitleaks |
| **YES** | `trivy` | Discovery; Resource Development | Container image, filesystem, Kubernetes manifest, and SBOM security scanner | https://github.com/aquasecurity/trivy |
| **YES** | `cdk` | Privilege Escalation; Discovery; Lateral Movement | Kubernetes penetration testing and container escape toolkit in Go | https://github.com/cdk-team/CDK |
| **YES** | `peirates` | Privilege Escalation; Discovery; Lateral Movement | Kubernetes cluster penetration and privilege escalation framework in Go | https://github.com/inguardians/peirates |
| **YES** | `kube-hunter` | Discovery; Privilege Escalation | Hunts for security weaknesses in Kubernetes clusters and open API ports | https://github.com/aquasecurity/kube-hunter |
| **YES** | `kube-bench` | Discovery; Privilege Escalation | Checks Kubernetes configuration against CIS Kubernetes Benchmark controls | https://github.com/aquasecurity/kube-bench |
| **YES** | `hashcat` | Credential Access; Resource Development | GPU-accelerated rule-based password recovery and hash audit utility | https://github.com/hashcat/hashcat |
| **YES** | `seclists` | Resource Development; Discovery; Credential Access | Comprehensive security assessment wordlists and fuzzing payload collection | https://github.com/danielmiessler/SecLists |
| **YES** | `cewl` | Resource Development; Credential Access | Custom word list generator spidering target websites for domain keywords | https://github.com/digininja/CeWL |
| **YES** | `amass` | Reconnaissance; Discovery | Attack surface mapping and external asset discovery engine (OWASP) | https://github.com/owasp-amass/amass |
| **YES** | `rustscan` | Discovery | Fast asynchronous port scanner written in Rust piping into Nmap | https://github.com/RustScan/RustScan |
| **YES** | `bettercap` | Credential Access; Collection; Discovery | Modular network attack, MITM, BLE, and WiFi monitoring framework in Go | https://github.com/bettercap/bettercap |
| **YES** | `ghidra` | Resource Development; Discovery | NSA open-source software reverse engineering suite with decompiler | https://github.com/NationalSecurityAgency/ghidra |
| **YES** | `pwntools` | Execution; Resource Development | Python 3 CTF and memory corruption exploit development framework | https://github.com/Gallopsled/pwntools |
| **YES** | `gef` | Execution; Resource Development | GDB Enhanced Features plug-in for exploit developers and reverse engineers | https://github.com/hugsy/gef |
| **YES** | `radare2` | Resource Development; Discovery | Multi-architecture command-line reverse engineering and binary analysis tool | https://github.com/radareorg/radare2 |
| **YES** | `dislocker` | Credential Access; Defense Impairment; Collection | BitLocker encrypted partition FUSE driver and metadata key decryptor | https://github.com/Aorimn/dislocker |
| **YES** | `libbde` | Credential Access; Collection | Library and CLI tools (bdemount) to access BitLocker Drive Encryption volumes | https://github.com/libyal/libbde |
| **YES** | `dnsmasq` | Initial Access; Command and Control; Collection | Lightweight DHCP, DNS, and TFTP server for rogue PXE network boot attacks | https://thekelleys.org.uk/dnsmasq/doc.html |
| **YES** | `bitpixie` | Privilege Escalation; Credential Access; Defense Impairment | BitLocker PXE boot downgrade and key extraction attack suite (CVE-2023-21563) | https://github.com/martanne/bitpixie |
| **YES** | `hivex` | Credential Access; Persistence; Defense Impairment | Windows Registry hive offline extraction and modification library and CLI tools | https://github.com/libguestfs/hivex |
| **YES** | `flashrom` | Persistence; Defense Impairment; Collection | BIOS/UEFI and SPI flash memory chip reading, writing, and auditing utility | https://www.flashrom.org |
| **YES** | `minicom` | Initial Access; Execution; Collection | Terminal emulation program for UART, U-Boot, and serial hardware debugging | https://salsa.debian.org/minicom-team/minicom |
| **YES** | `jefferson` | Resource Development; Collection; Discovery | JFFS2 filesystem extraction and unpacking tool for embedded firmware analysis | https://github.com/sviehb/jefferson |
| **YES** | `squashfs-tools` | Resource Development; Collection; Discovery | SquashFS filesystem creation and extraction (unsquashfs) utilities | https://github.com/plougher/squashfs-tools |
| **YES** | `efibootmgr` | Persistence; Defense Impairment | Linux user-space utility to inspect and manipulate UEFI Boot Manager entries | https://github.com/rhboot/efibootmgr |
| **YES** | `tpmgenie` | Defense Impairment; Credential Access; Stealth | TPM bus MITM and command interception security assessment framework | https://github.com/nccgroup/TPMGenie |
| **YES** | `pico-tpmsniffer` | Credential Access; Collection | Raspberry Pi Pico RP2040 LPC bus TPM sniffer firmware and scripts | https://github.com/stacksmashing/pico-tpmsniffer |
| **YES** | `arp-scan` | Discovery | Layer 2 ARP network discovery scanner bypassing local host firewalls | https://github.com/royhills/arp-scan |
| **YES** | `mitm6` | Credential Access; Lateral Movement; Initial Access | Rogue DHCPv6 DNS server poisoner for Windows Active Directory credential relay | https://github.com/dirkjanm/mitm6 |
| **YES** | `pretender` | Credential Access; Lateral Movement; Initial Access | Local network MITM spoofing tool in Go handling mDNS, LLMNR, and DHCPv6 | https://github.com/RedTeamPentesting/pretender |
| **YES** | `snaffler` | Discovery; Credential Access; Collection | Automated SMB network share file and credential auditor for Windows domains | https://github.com/SnaffCon/Snaffler |
| **YES** | `smbmap` | Discovery; Collection; Lateral Movement | Handy SMB share enumeration and permissions audit tool | https://github.com/ShawnDEvans/smbmap |
| **YES** | `bloodhound-python` | Discovery; Lateral Movement; Privilege Escalation | Python-based Active Directory ingestor for BloodHound running from Linux | https://github.com/dirkjanm/BloodHound.py |
| **YES** | `pspy` | Discovery; Privilege Escalation; Collection | Unprivileged Linux process snooper capturing cron jobs and command arguments | https://github.com/DominicBreuker/pspy |
| **YES** | `unix-privesc-check` | Privilege Escalation; Discovery | Shell script auditing UNIX systems for privilege escalation vectors | https://pentestmonkey.net/tools/unix-privesc-check |
| **YES** | `sshpass` | Lateral Movement; Execution; Credential Access | Non-interactive SSH password authentication provider for lateral pivoting | https://sourceforge.net/projects/sshpass/ |
| **YES** | `updog` | Command and Control; Exfiltration; Collection | Lightweight HTTP staging server supporting file uploads and downloads | https://github.com/sc0tfree/updog |
| **YES** | `pwncat-cs` | Command and Control; Persistence; Privilege Escalation | Interactive reverse/bind shell handler with automated stabilization | https://github.com/calebstewart/pwncat |
| **YES** | `donut` | Defense Impairment; Execution; Stealth | Position-independent shellcode generator from .NET, PE, and DLL files | https://github.com/TheWover/donut |
| **YES** | `openvas` | Discovery; Initial Access | Full-featured vulnerability scanner and management suite (OpenVAS / GVM) | https://github.com/greenbone/openvas-scanner |
| **YES** | `wpscan` | Discovery; Initial Access; Reconnaissance | WordPress black box vulnerability and plugin/theme security scanner | https://github.com/wpscanteam/wpscan |
| **YES** | `dnsrecon` | Reconnaissance; Discovery | Comprehensive DNS enumeration and zone transfer reconnaissance utility in Python | https://github.com/darkoperator/dnsrecon |
| **YES** | `dnsenum` | Reconnaissance; Discovery | Multithreaded DNS enumeration script auditing subdomains and zone transfers | https://github.com/fwaeytens/dnsenum |
| **YES** | `recon-ng` | Reconnaissance; Discovery | Modular full-featured web reconnaissance and OSINT framework in Python | https://github.com/lanmaster53/recon-ng |
| **YES** | `setoolkit` | Initial Access; Resource Development; Execution | Social-Engineer Toolkit for authorized credential harvesting and social engineering | https://github.com/trustedsec/social-engineer-toolkit |
| **YES** | `newman` | Discovery; Collection | Command-line collection runner and API testing harness for Postman | https://github.com/postmanlabs/newman |
