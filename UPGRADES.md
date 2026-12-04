# PentOS Modernization: Recommended Tooling Upgrades (10-Year Gap Analysis)

This document provides a comprehensive inventory of industry-standard security tools developed, standardized, or popularized over the past decade (2014–2026) that are not currently installed or packaged in the base PentOS distribution.

When PentOS was originally architected (~2014–2016 on CentOS 6/7), penetration testing focused heavily on perimeter network exploitation, unauthenticated SMB vulnerabilities, Perl/Python 2 CGI scanners, and basic CPU dictionary attacks. Over the last ten years, the offensive security landscape shifted fundamentally toward:

1. **Active Directory & Identity Infrastructure**: Graph-based privilege path analysis (BloodHound), Kerberos abuse, AD Certificate Services (AD CS) exploitation, and RPC coercion.
2. **High-Concurrency Go and Rust Toolchains**: High-speed, multi-threaded asynchronous network and web discovery tools (ProjectDiscovery suite, `ffuf`, `feroxbuster`, `RustScan`) replacing legacy single-threaded Python/Perl scripts.
3. **Cloud, Container & API Attack Surfaces**: AWS/Azure/GCP auditing frameworks (`Pacu`, `ROADtools`), Kubernetes exploitation (`CDK`, `kube-hunter`), and OpenAPI/GraphQL fuzzers.
4. **Pivoting & Modern C2 Frameworks**: User-space TUN interface pivoting (`Ligolo-ng`), encrypted HTTP/WebSocket tunneling (`Chisel`), and cross-platform Go/C C2 agents (`Sliver`, `Havoc`) replacing plain Meterpreter TCP payloads.
5. **Modern Binary Analysis**: NSA `Ghidra` decompiler and modern GDB enhancements (`GEF`, `pwndbg`) superseding basic GDB/objdump workflows.

---

## Tool Upgrade Inventory

### Category 1: Active Directory, Kerberos & Identity Infrastructure

#### 1. BloodHound Community Edition (CE) & SharpHound
- **Category**: Active Directory & Azure/Entra ID Graph Analysis
- **Description**: Uses graph theory to reveal hidden, unintended relationship paths and attack paths within an Active Directory or Azure domain (e.g., ACL abuse, nested group memberships, local admin rights).
- **Why It Is Critical**: Replaces manual LDAP queries and blind enumeration. BloodHound is the industry benchmark for identifying domain privilege escalation paths.
- **Project URL**: https://github.com/SpecterOps/BloodHound
- **RHEL 10 Deployment Strategy**: Deploy BloodHound CE via Docker/Podman container (PostgreSQL + Neo4j backend), with Python ingestor (`bloodhound-python`) installed via `pipx`.

#### 2. Impacket Standalone CLI Utilities
- **Category**: Windows/Active Directory Network Protocol Toolkit
- **Description**: A comprehensive collection of Python classes and standalone scripts for working with network protocols (SMB, MSRPC, NTLM, Kerberos, WMI). Key scripts include `secretsdump.py`, `wmiexec.py`, `psexec.py`, `ntlmrelayx.py`, `smbserver.py`, `ticketConverter.py`, and `GetNPUsers.py`.
- **Why It Is Critical**: While the underlying `impacket` Python library is installed in PentOS, the standalone CLI binaries are not symlinked into system `$PATH`. They represent the primary post-exploitation toolkit against Windows enterprise environments.
- **Project URL**: https://github.com/fortra/impacket
- **RHEL 10 Deployment Strategy**: Install via system-wide pipx (`pipx install impacket --include-apps`) or symlink entrypoints from `/opt/pentos/venvs/pentos-sec/bin/` to `/usr/local/bin/`.

#### 3. Certipy
- **Category**: Active Directory Certificate Services (AD CS) Exploitation
- **Description**: Comprehensive tool for enumerating, analyzing, and exploiting Active Directory Certificate Services vulnerabilities (ESC1 through ESC16, Golden Certificates, PKINIT abuse).
- **Why It Is Critical**: AD CS misconfigurations have become one of the most prevalent Active Directory domain takeover vectors since 2021; PentOS currently lacks any native AD CS auditing tool.
- **Project URL**: https://github.com/ly4k/Certipy
- **RHEL 10 Deployment Strategy**: Deploy via pipx (`pipx install certipy-ad`).

#### 4. Coercer
- **Category**: Windows Authentication Coercion
- **Description**: A multi-protocol automated tool to coerce a remote Windows machine to authenticate to an arbitrary listener (e.g., `ntlmrelayx`) via various RPC interfaces including MS-RPRN (PrintBug), MS-EFSR (PetitPotam), MS-FSRVP (ShadowCoerce), and MS-DFSNM (DFSCoerce).
- **Why It Is Critical**: Automates cross-protocol NTLM relay attacks and domain controller compromise without needing unpatched MS17-010 exploits.
- **Project URL**: https://github.com/p0dalirius/Coercer
- **RHEL 10 Deployment Strategy**: Deploy via pipx (`pipx install coercer`).

#### 5. Kerbrute
- **Category**: Kerberos Pre-Authentication Enumeration & Brute-Forcing
- **Description**: High-speed Go-based utility that performs Kerberos pre-authentication requests to quickly enumerate valid Active Directory accounts, perform password spraying, and test brute-force passwords without generating high-noise Windows event log failures.
- **Why It Is Critical**: Kerberos pre-auth checks are substantially faster and stealthier than SMB login attempts and do not trigger account lockouts if configured for user-enumeration mode.
- **Project URL**: https://github.com/ropnop/kerbrute
- **RHEL 10 Deployment Strategy**: Precompiled static Golang binary placed into `/usr/local/bin/kerbrute`.

#### 6. Evil-WinRM
- **Category**: Windows Remote Management (WinRM) Shell
- **Description**: The definitive remote management exploitation shell for Windows and Active Directory. Supports NTLM hash passing (Pass-the-Hash), Kerberos authentication, file transfer, memory script execution, and AMSI bypass.
- **Why It Is Critical**: Modern Windows environments frequently disable legacy SMBv1/v2 or block administrative shares; WinRM (ports 5985/5986) is often open for management and serves as the primary initial access shell.
- **Project URL**: https://github.com/Hackplayers/evil-winrm
- **RHEL 10 Deployment Strategy**: Ruby gem installed via `gem install evil-winrm` or packaged container.

#### 7. PKINITtools
- **Category**: Kerberos PKINIT & Shadow Credentials Exploitation
- **Description**: Utilities for manipulating Kerberos PKINIT and certificate-based tickets (`gettgtpkinit.py`, `gets4uticket.py`). Used extensively with Golden Certificate attacks and Shadow Credentials (`msDS-KeyCredentialLink`).
- **Why It Is Critical**: Essential companion to Certipy and modern Kerberos ticket forging when exploiting certificate-based domain persistence.
- **Project URL**: https://github.com/dirkjanm/PKINITtools
- **RHEL 10 Deployment Strategy**: Deployed in `/opt/pentos/venvs/pentos-sec` with CLI symlinks.

---

### Category 2: Modern Web Application, API & Attack Surface Discovery

#### 8. Nuclei
- **Category**: Fast, Template-Driven Vulnerability Scanner
- **Description**: High-speed, highly configurable vulnerability scanner powered by YAML-based templates. Covers CVE detection, misconfigurations, default credentials, exposed panels, and out-of-band application testing (OAST).
- **Why It Is Critical**: Replaces slow, static scanners like Nikto. Thousands of community-maintained templates make it the modern standard for fast regression testing and zero-day exposure scanning.
- **Project URL**: https://github.com/projectdiscovery/nuclei
- **RHEL 10 Deployment Strategy**: Compiled static Go binary installed into `/usr/local/bin/nuclei`, with automated template updates (`nuclei -update-templates`).

#### 9. ffuf (Fuzz Faster U Fool)
- **Category**: High-Performance Web Content & Directory Fuzzer
- **Description**: Extremely fast web fuzzer written in Go for discovering virtual hosts, hidden directories, endpoints, and HTTP request parameters.
- **Why It Is Critical**: Exponentially faster than legacy Java-based DirBuster or Python W3AF/Dirsearch; supports complex multi-wordlist fuzzing, regex filtering, and calibration.
- **Project URL**: https://github.com/ffuf/ffuf
- **RHEL 10 Deployment Strategy**: Compiled Go binary placed into `/usr/local/bin/ffuf`.

#### 10. feroxbuster
- **Category**: Multi-Threaded Recursive Content Discovery
- **Description**: Fast, simple, recursive content discovery tool written in Rust. Features automatic wildcard detection, response filtering, and native SOCKS/HTTP proxying.
- **Why It Is Critical**: Provides unmatched recursion speed and low resource footprint for deep web application directory traversal.
- **Project URL**: https://github.com/epi052/feroxbuster
- **RHEL 10 Deployment Strategy**: Precompiled Linux x86_64 binary placed in `/usr/local/bin/feroxbuster`.

#### 11. httpx
- **Category**: Multi-Purpose HTTP Probing & Fingerprinting Toolkit
- **Description**: Fast and modular HTTP probe toolkit written in Go that allows running multiple probes (status codes, titles, technology detection, TLS details, favicon hashes, and CDN detection) across millions of hosts concurrently.
- **Why It Is Critical**: Replaces manual `curl` loops and legacy Python status checkers during external attack surface reconnaissance.
- **Project URL**: https://github.com/projectdiscovery/httpx
- **RHEL 10 Deployment Strategy**: Compiled Go binary placed into `/usr/local/bin/httpx`.

#### 12. Subfinder
- **Category**: Passive Subdomain Reconnaissance
- **Description**: Fast passive subdomain discovery tool that aggregates data from passive online sources (Certificate Transparency logs, DNS databases, search engines) without touching target infrastructure directly.
- **Why It Is Critical**: Provides immediate, non-intrusive domain asset mapping before active scanning commences.
- **Project URL**: https://github.com/projectdiscovery/subfinder
- **RHEL 10 Deployment Strategy**: Compiled Go binary placed into `/usr/local/bin/subfinder`.

#### 13. Katana
- **Category**: Next-Generation Web Crawling & Spidering
- **Description**: Next-generation web crawler that supports both standard headless HTTP requests and fully rendered headless Chromium browser execution to discover hidden JavaScript endpoints and APIs.
- **Why It Is Critical**: Modern single-page applications (React, Angular, Vue) cannot be audited with legacy HTML parsers; Katana renders dynamic DOM trees to extract endpoints.
- **Project URL**: https://github.com/projectdiscovery/katana
- **RHEL 10 Deployment Strategy**: Compiled Go binary deployed to `/usr/local/bin/katana`.

#### 14. Arjun
- **Category**: HTTP Parameter Discovery Suite
- **Description**: Python 3 parameter discovery tool that automatically discovers hidden HTTP GET/POST/JSON parameters using heuristic analysis and minimal requests.
- **Why It Is Critical**: Uncovers unlinked backend parameters prone to SQLi, SSRF, XSS, and authorization bypasses.
- **Project URL**: https://github.com/s0md3v/Arjun
- **RHEL 10 Deployment Strategy**: Deploy via pipx (`pipx install arjun`).

#### 15. Kiterunner
- **Category**: Context-Aware API Directory Brute-Forcing
- **Description**: Specialized content discovery tool written in Go specifically built for modern REST and OpenAPI/Swagger endpoints using dataset graphs rather than flat wordlists.
- **Why It Is Critical**: Modern APIs frequently reject standard root directory requests; Kiterunner reconstructs API routing trees based on common framework architectures.
- **Project URL**: https://github.com/assetnote/kiterunner
- **RHEL 10 Deployment Strategy**: Precompiled binary placed into `/usr/local/bin/kr`.

#### 16. mitmproxy
- **Category**: Interactive SSL/TLS Intercepting Proxy & Scripting Engine
- **Description**: A free and open-source interactive HTTPS proxy with console (`mitmproxy`), web GUI (`mitmweb`), and headless scriptable (`mitmdump`) interfaces.
- **Why It Is Critical**: Provides fully programmable, headless traffic interception and modification via Python scripts, essential for automated API and thick-client testing.
- **Project URL**: https://github.com/mitmproxy/mitmproxy
- **RHEL 10 Deployment Strategy**: Deployed via system-wide pipx (`pipx install mitmproxy`).

#### 17. Caido
- **Category**: Lightweight Intercepting Web Security Proxy
- **Description**: A modern, lightweight alternative to Burp Suite written in Rust. Designed with a daemon/client architecture and low memory footprint.
- **Why It Is Critical**: Provides a modern, responsive proxy interface without the high JVM memory overhead of Burp Suite.
- **Project URL**: https://caido.io / https://github.com/caido/caido
- **RHEL 10 Deployment Strategy**: Standalone binary placed into `/opt/pentos/apps/caido`.

#### 18. jwt-tool
- **Category**: JSON Web Token (JWT) Security Auditing Toolkit
- **Description**: Python toolkit for validating, forging, scanning, and cracking JSON Web Tokens (e.g., `none` algorithm attacks, key confusion, signature stripping, JWKS spoofing).
- **Why It Is Critical**: JWTs are standard for modern web and API microservice authentication; PentOS previously had no automated JWT auditing capabilities.
- **Project URL**: https://github.com/ticarpi/jwt_tool
- **RHEL 10 Deployment Strategy**: Installed via pipx or cloned into `/opt/pentos/apps/jwt_tool`.

---

### Category 3: Tunneling, Pivoting & Modern C2 Post-Exploitation

#### 19. Ligolo-ng
- **Category**: Layer 3 TUN-Interface Tunneling & Pivoting
- **Description**: Modern, lightweight, fast tool that establishes reverse tunnels using native TUN virtual network interfaces instead of slow SOCKS proxies.
- **Why It Is Critical**: Eliminates the overhead, unreliability, and `proxychains` DNS leaks of standard SOCKS4/5 proxies. Allows the operator to run Nmap, Masscan, and tools directly against internal target subnets natively.
- **Project URL**: https://github.com/tnpitsecurity/ligolo-ng
- **RHEL 10 Deployment Strategy**: Precompiled proxy and agent binaries placed in `/usr/local/bin/ligolo-proxy` and `/opt/pentos/payloads/ligolo-agent`.

#### 20. Chisel
- **Category**: Fast TCP/UDP Tunneling Over HTTP/WebSocket
- **Description**: Fast TCP/UDP tunnel, transported over HTTP, secured via SSH. Written in Go. Includes client and server in a single binary.
- **Why It Is Critical**: Easily traverses restrictive corporate firewalls and deep-packet-inspection egress proxies by encapsulating raw sockets in standard HTTPS traffic.
- **Project URL**: https://github.com/jpillora/chisel
- **RHEL 10 Deployment Strategy**: Compiled Go binary placed into `/usr/local/bin/chisel`.

#### 21. PEASS-ng (LinPEAS & WinPEAS)
- **Category**: Automated Privilege Escalation Scanning
- **Description**: Privilege Escalation Awesome Scripts Suite. Automatically searches for misconfigurations, writable service binaries, vulnerable kernel versions, credentials in memory/files, and sudo privileges on Linux and Windows hosts.
- **Why It Is Critical**: Replaces manual checklists and legacy scripts (`linux-exploit-suggester`, `unix-privesc-check`) with actively maintained, color-coded situational awareness engines.
- **Project URL**: https://github.com/peass-ng/PEASS-ng
- **RHEL 10 Deployment Strategy**: Automated sync script to `/opt/pentos/payloads/peass/`.

#### 22. Sliver
- **Category**: Open Source Command & Control (C2) Framework
- **Description**: Modern, cross-platform adversary emulation and C2 framework developed in Go by Bishop Fox. Features mTLS, WireGuard, HTTP(S), and DNS C2 listeners, in-memory execution, process injection, and dynamic payload compilation.
- **Why It Is Critical**: Metasploit payloads are heavily fingerprinted and blocked by modern EDRs; Sliver provides an open-source, production-grade red team C2 platform.
- **Project URL**: https://github.com/BishopFox/sliver
- **RHEL 10 Deployment Strategy**: Precompiled multi-architecture server and client binaries placed into `/opt/pentos/apps/sliver/`.

#### 23. Havoc
- **Category**: Modern Post-Exploitation C2 Framework
- **Description**: Modern, malleable command and control framework written in C++ and Go, featuring a Demon payload written in C and ASM with indirect syscalls and sleep obfuscation.
- **Why It Is Critical**: Designed specifically to emulate modern advanced persistent threat (APT) evasion techniques against endpoint detection and response (EDR) solutions.
- **Project URL**: https://github.com/HavocFramework/Havoc
- **RHEL 10 Deployment Strategy**: Compiled client and server hosted in `/opt/pentos/apps/havoc/`.

#### 24. Pypykatz
- **Category**: Pure Python Mimikatz Implementation
- **Description**: Pure Python implementation of Mimikatz. Capable of parsing LSASS minidump files, SAM hives, SECURITY hives, and NTDS.dit files offline on Linux without needing Windows or Wine.
- **Why It Is Critical**: Enables offline credential extraction from memory dumps directly on the analyst workstation without deploying noisy binaries to the target.
- **Project URL**: https://github.com/skelsec/pypykatz
- **RHEL 10 Deployment Strategy**: Deploy via pipx (`pipx install pypykatz`).

---

### Category 4: Cloud, Container & Secret Auditing

#### 25. Pacu
- **Category**: AWS Cloud Exploitation Framework
- **Description**: The open-source AWS exploitation framework created by Rhino Security Labs. Designed for modular penetration testing of Amazon Web Services environments (IAM privilege escalation, S3 auditing, Lambda backdoor insertion).
- **Why It Is Critical**: Replaces passive cloud audit scripts with active attack modules for cloud-native infrastructure assessments.
- **Project URL**: https://github.com/RhinoSecurityLabs/pacu
- **RHEL 10 Deployment Strategy**: Deploy via pipx or dedicated virtual environment in `/opt/pentos/venvs/pacu`.

#### 26. TruffleHog
- **Category**: High-Entropy Secret & Key Detector
- **Description**: Scans git repositories, filesystems, and S3 buckets for high-entropy strings and leaked secrets, validating found credentials against 800+ provider APIs in real time.
- **Why It Is Critical**: Hardcoded secrets (AWS keys, Slack webhooks, SSH private keys) are a primary initial compromise vector in modern cloud and DevOps environments.
- **Project URL**: https://github.com/trufflesecurity/trufflehog
- **RHEL 10 Deployment Strategy**: Precompiled Go binary placed into `/usr/local/bin/trufflehog`.

#### 27. Gitleaks
- **Category**: Git Repository Secret Scanning
- **Description**: Fast, lightweight SAST tool for detecting hardcoded secrets like passwords, API keys, and tokens in git repositories and commits.
- **Why It Is Critical**: Fast pre-commit and post-clone auditing of developer repositories during internal infrastructure reviews.
- **Project URL**: https://github.com/gitleaks/gitleaks
- **RHEL 10 Deployment Strategy**: Precompiled Go binary placed into `/usr/local/bin/gitleaks`.

#### 28. Trivy
- **Category**: Container Image, Filesystem & SBOM Vulnerability Scanner
- **Description**: Comprehensive vulnerability, misconfiguration, secret, and software supply chain scanner for container images, VM filesystems, and Kubernetes manifests.
- **Why It Is Critical**: Modern enterprise penetration tests regularly require assessing container images and microservice supply chains.
- **Project URL**: https://github.com/aquasecurity/trivy
- **RHEL 10 Deployment Strategy**: Official RPM repository or standalone binary placed into `/usr/local/bin/trivy`.

#### 29. CDK & Peirates
- **Category**: Kubernetes Penetration Testing Frameworks
- **Description**: Specialized penetration testing tools designed to audit Kubernetes clusters, escape container runtimes, leverage privileged service account tokens, and exploit cluster RBAC misconfigurations.
- **Why It Is Critical**: Essential for evaluating microservice boundary controls and cluster-level privilege escalation.
- **Project URL**: https://github.com/cdk-team/CDK / https://github.com/inguardians/peirates
- **RHEL 10 Deployment Strategy**: Static standalone binaries archived under `/opt/pentos/payloads/k8s/`.

#### 30. kube-hunter & kube-bench
- **Category**: Kubernetes CIS Compliance & Threat Hunter
- **Description**: `kube-bench` checks whether Kubernetes is deployed in accordance with CIS Kubernetes Benchmark best practices; `kube-hunter` hunts for security weaknesses in open ports, API servers, and etcd clusters.
- **Why It Is Critical**: Automates infrastructure verification against established industry hardening standards for Kubernetes deployments.
- **Project URL**: https://github.com/aquasecurity/kube-bench / https://github.com/aquasecurity/kube-hunter
- **RHEL 10 Deployment Strategy**: Deploy via pipx / standalone binaries.

---

### Category 5: Password Cracking, Wordlists & Reconnaissance

#### 31. Hashcat
- **Category**: GPU-Accelerated Password Recovery Utility
- **Description**: The world's fastest password recovery utility, supporting hundreds of hash algorithms, rule engines, mask attacks, and OpenCL/CUDA acceleration.
- **Why It Is Critical**: While PentOS includes John the Ripper (CPU), Hashcat is the gold standard for high-throughput GPU-accelerated cracking of NTLM, Kerberos, and encrypted archive hashes.
- **Project URL**: https://github.com/hashcat/hashcat
- **RHEL 10 Deployment Strategy**: Compile from source or install via EPEL 10 / RPM Fusion with OpenCL runtime packages.

#### 32. SecLists
- **Category**: Security Assessment Wordlist Collection
- **Description**: The definitive collection of multiple types of lists used during security assessments (usernames, passwords, URLs, sensitive data patterns, fuzzing payloads, web shells).
- **Why It Is Critical**: PentOS only includes the basic `rockyou.txt` dictionary; SecLists is required for modern web fuzzing, API discovery, and credential spraying.
- **Project URL**: https://github.com/danielmiessler/SecLists
- **RHEL 10 Deployment Strategy**: Clone into `/usr/share/seclists` or `/opt/pentos/wordlists/seclists`.

#### 33. CeWL (Custom Word List Generator)
- **Category**: Targeted Wordlist Spidering
- **Description**: Ruby app that spiders a target website to a specified depth and generates a customized dictionary of keywords for targeted password cracking.
- **Why It Is Critical**: Produces target-specific wordlists incorporating company branding, project codenames, and domain terminology for credential attacks.
- **Project URL**: https://github.com/digininja/CeWL
- **RHEL 10 Deployment Strategy**: Installed via Ruby gem or system package.

#### 34. OWASP Amass
- **Category**: In-Depth Attack Surface Mapping & Asset Discovery
- **Description**: Comprehensive attack surface mapping tool that performs active DNS enumeration, scraping, web archive analysis, and IP routing registry queries to map external networks.
- **Why It Is Critical**: Far more exhaustive than simple DNS zone transfers or brute-force tools, producing comprehensive visual graph outputs of an organization's perimeter.
- **Project URL**: https://github.com/owasp-amass/amass
- **RHEL 10 Deployment Strategy**: Precompiled Go binary placed into `/usr/local/bin/amass`.

#### 35. RustScan
- **Category**: Ultra-Fast Port Scanner
- **Description**: Modern port scanner written in Rust capable of scanning all 65,535 ports in under 3 seconds using asynchronous sockets, automatically piping open ports into Nmap for detailed service and script enumeration.
- **Why It Is Critical**: Significantly accelerates perimeter discovery by decoupling port discovery from service interrogation.
- **Project URL**: https://github.com/RustScan/RustScan
- **RHEL 10 Deployment Strategy**: Precompiled binary placed into `/usr/local/bin/rustscan`.

#### 36. Bettercap
- **Category**: Modular Network Attack & Man-in-the-Middle Framework
- **Description**: The modern replacement for Ettercap and MITMf. Written in Go, it provides real-time network sniffing, ARP/DNS/DHCPv6 spoofing, Bluetooth Low Energy (BLE) scanning, and WiFi handshake capture.
- **Why It Is Critical**: Ettercap and legacy MITM scripts are obsolete; Bettercap provides a robust, multi-transport framework for Layer 2/3 and wireless interception.
- **Project URL**: https://github.com/bettercap/bettercap
- **RHEL 10 Deployment Strategy**: Compiled Go binary placed into `/usr/local/bin/bettercap`.

---

### Category 6: Binary Analysis, Reverse Engineering & Exploit Development

#### 37. Ghidra
- **Category**: Software Reverse Engineering (SRE) Suite & Decompiler
- **Description**: The National Security Agency's open-source software reverse engineering suite. Features a high-fidelity decompiler supporting x86, ARM, MIPS, PowerPC, and RISC-V architectures, automated scriptable analysis, and headless mode.
- **Why It Is Critical**: Displaces commercial IDA Pro dependencies and raw disassembly tools (GDB, objdump), providing advanced C pseudocode decompilation for firmware and binary vulnerability research.
- **Project URL**: https://github.com/NationalSecurityAgency/ghidra
- **RHEL 10 Deployment Strategy**: Deployed under `/opt/pentos/apps/ghidra` running on OpenJDK 21 LTS, with a CLI launcher in `/usr/local/bin/ghidra`.

#### 38. pwntools
- **Category**: CTF & Exploit Development Framework
- **Description**: Python 3 exploit development framework designed for rapid prototyping of memory corruption exploits (buffer overflows, ROP chain generation, format string attacks, shellcraft, ELF manipulation).
- **Why It Is Critical**: Standardizes socket communication, binary wrapping, and architecture-specific payload generation for modern exploit research.
- **Project URL**: https://github.com/Gallopsled/pwntools
- **RHEL 10 Deployment Strategy**: Installed inside `/opt/pentos/venvs/pentos-sec` with CLI utilities exposed.

#### 39. GEF (GDB Enhanced Features) & Pwndbg
- **Category**: Modern GDB Exploit Development Plug-Ins
- **Description**: Modular GDB extensions designed for exploit developers and reverse engineers, providing visual registers, memory dereferencing, heap visualization (glibc heap parsing), canaries, and ROP gadgets.
- **Why It Is Critical**: Vanilla GDB lacks context display; GEF and Pwndbg provide real-time register, stack, and disassembly inspection during dynamic binary debugging.
- **Project URL**: https://github.com/hugsy/gef / https://github.com/pwndbg/pwndbg
- **RHEL 10 Deployment Strategy**: Deployed in `/opt/pentos/apps/gef` and configured in `/etc/skel/.gdbinit`.

#### 40. Radare2 & Cutter
- **Category**: Open Source Reverse Engineering Framework & GUI
- **Description**: Multi-architecture command-line reverse engineering framework (`radare2`) paired with its modern Qt GUI frontend (`Cutter`).
- **Why It Is Critical**: Offers rapid, lightweight binary inspection, disassembling, patching, and debugging without the heavyweight JVM overhead of Ghidra.
- **Project URL**: https://github.com/radareorg/radare2 / https://github.com/rizinorg/cutter
- **RHEL 10 Deployment Strategy**: Packaged RPM or compiled from source for RHEL 10.

---

## Summary & Implementation Roadmap

| Priority | Category | Key Tools | Primary Value |
|---|---|---|---|
| **Tier 1 (Immediate)** | Active Directory & Identity | BloodHound CE, Impacket CLI, Certipy, Coercer, Kerbrute, Evil-WinRM | Complete modern enterprise AD / Kerberos assessment capability |
| **Tier 1 (Immediate)** | Web & Attack Surface | Nuclei, ffuf, feroxbuster, httpx, subfinder, mitmproxy | High-throughput Go/Rust fuzzing and automated CVE validation |
| **Tier 2 (High)** | Pivoting & C2 | Ligolo-ng, Chisel, PEASS-ng, Sliver, Pypykatz | True Layer-3 network pivoting and modern EDR-aware C2 operations |
| **Tier 2 (High)** | Wordlists & Password Recovery | Hashcat, SecLists, CeWL | GPU-accelerated hash recovery and exhaustive fuzzing payloads |
| **Tier 3 (Medium)** | Cloud & Container | Pacu, TruffleHog, Trivy, CDK, Gitleaks | Cloud-native, container, and secret exposure auditing |
| **Tier 3 (Medium)** | Reverse Engineering | Ghidra, pwntools, GEF, Radare2 | Advanced decompiler and exploit development toolchain |
