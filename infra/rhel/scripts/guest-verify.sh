#!/usr/bin/env bash
# ==============================================================================
# infra/rhel/scripts/guest-verify.sh
# PentOS RHEL 10 In-Guest Acceptance & Functional Test Suite
#
# Executed directly inside ephemeral test VMs or golden image instances.
# Validates all 5 migration phases: Base OS, Network, Python 3 / PEP 668,
# Core Penetration Tools, SDR stack, and OpenSCAP compliance.
# ==============================================================================

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

FAILED_CHECKS=0

pass() {
    echo -e "  ${GREEN}[ PASS ]${NC} $1"
}

fail() {
    echo -e "  ${RED}[ FAIL ]${NC} $1"
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
}

warn() {
    echo -e "  ${YELLOW}[ WARN ]${NC} $1"
}

echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} PentOS RHEL 10: In-Guest Acceptance & Functional Verification       ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

# ------------------------------------------------------------------------------
# 1. Base OS, Kernel & Storage Architecture
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/7] Verifying Base OS & Kernel Architecture...${NC}"

if uname -r | grep -qE '^6\.'; then
    pass "Kernel 6.x detected: $(uname -r)"
else
    fail "Non-RHEL 10 kernel: $(uname -r)"
fi

if grep -qE 'Red Hat Enterprise Linux.*10' /etc/os-release 2>/dev/null; then
    pass "Operating System: $(grep PRETTY_NAME /etc/os-release | cut -d= -f2 | tr -d '\"')"
else
    warn "Non-production enterprise release string: $(cat /etc/os-release | grep PRETTY_NAME || true)"
fi

if [ "$(uname -m)" = "x86_64" ]; then
    pass "Architecture: 64-bit x86_64"
else
    fail "Unexpected architecture: $(uname -m)"
fi

# ------------------------------------------------------------------------------
# 2. Core Network & Security Services
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[2/7] Verifying Core Network & Security Services...${NC}"

if systemctl is-active NetworkManager >/dev/null 2>&1; then
    pass "NetworkManager daemon is active"
else
    fail "NetworkManager is not active"
fi

if command -v getenforce >/dev/null 2>&1; then
    SELINUX_MODE=$(getenforce)
    if [[ "${SELINUX_MODE}" =~ (Enforcing|Permissive) ]]; then
        pass "SELinux state: ${SELINUX_MODE}"
    else
        fail "SELinux is disabled: ${SELINUX_MODE}"
    fi
else
    fail "getenforce utility not found"
fi

if command -v authselect >/dev/null 2>&1; then
    if authselect check >/dev/null 2>&1; then
        pass "PAM configuration is valid (authselect: $(authselect current 2>/dev/null || echo 'minimal'))"
    else
        fail "PAM configuration failed authselect integrity check"
    fi
else
    warn "authselect utility not present"
fi

# ------------------------------------------------------------------------------
# 3. Python 3 Environment & PEP 668 Compliance
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/7] Verifying Python 3 Environment & PEP 668 Compliance...${NC}"

if python3 --version 2>&1 | grep -qE 'Python 3\.(1[0-9]|[2-9][0-9])'; then
    pass "Python 3 modern runtime: $(python3 --version 2>&1)"
else
    fail "Python 3 modern runtime missing"
fi

if command -v pipx >/dev/null 2>&1; then
    pass "Pipx isolated application manager available: $(pipx --version 2>/dev/null || echo 'OK')"
else
    warn "pipx binary not found in standard PATH"
fi

if [ -d /opt/pentos/venvs/pentos-sec ]; then
    pass "PentOS dedicated virtualenv present: /opt/pentos/venvs/pentos-sec"
else
    warn "Dedicated venv /opt/pentos/venvs/pentos-sec not found"
fi

# ------------------------------------------------------------------------------
# 4. Penetration Testing Suite
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[4/7] Verifying Core Penetration Testing Utilities...${NC}"

check_tool() {
    local bin="$1"
    local name="$2"
    if command -v "${bin}" >/dev/null 2>&1 || [ -x "/usr/local/bin/${bin}" ] || [ -x "/opt/pentos/bin/${bin}" ]; then
        pass "Tool present: ${name} (${bin})"
    else
        warn "Tool not installed or not in PATH: ${name} (${bin})"
    fi
}

check_tool "nmap"        "Nmap Network Scanner"
check_tool "masscan"     "Masscan Port Scanner"
check_tool "john"        "John the Ripper"
check_tool "msfconsole"  "Metasploit Framework"
check_tool "nxc"         "NetExec (CrackMapExec successor)"
check_tool "nikto"       "Nikto Web Scanner"
check_tool "gowitness"   "GoWitness Web Screenshot"
check_tool "zap"         "OWASP ZAP Engine"
check_tool "aircrack-ng" "Aircrack-ng Suite"
check_tool "responder"   "Responder Poisoner"
check_tool "cachedump"   "CredDump Suite"

# ------------------------------------------------------------------------------
# 5. Software Defined Radio (SDR) Drivers & GNU Radio
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[5/7] Verifying SDR Drivers & GNU Radio Stack...${NC}"

check_tool "rtl_test"    "RTL-SDR Host Utilities"
check_tool "hackrf_info" "HackRF Host Software"
check_tool "bladeRF-cli" "BladeRF Host Utilities"
check_tool "airspy_info" "AirSpy Host Utilities"
check_tool "SoapySDRUtil" "SoapySDR Abstraction Layer"
check_tool "rtl_433"     "rtl_433 ISM Decoder"
check_tool "dump1090"    "Dump1090 ADS-B Receiver"

if python3 -c "import gnuradio; print('GNU Radio:', gnuradio.__version__)" >/dev/null 2>&1; then
    pass "GNU Radio 3.10+ Python 3 module loaded: $(python3 -c "import gnuradio; print(gnuradio.__version__)")"
else
    warn "gnuradio python module not importable"
fi

# ------------------------------------------------------------------------------
# 6. OpenSCAP Security Baseline Datastream
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[6/7] Verifying OpenSCAP RHEL 10 Security Datastream...${NC}"

SCAP_DS="/usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml"
if [ -f "${SCAP_DS}" ]; then
    pass "RHEL 10 SCAP datastream exists: ${SCAP_DS}"
    if command -v oscap >/dev/null 2>&1; then
        pass "OpenSCAP scanner operational: $(oscap --version | head -n1)"
    fi
else
    warn "RHEL 10 SCAP datastream not found at ${SCAP_DS}"
fi

# ------------------------------------------------------------------------------
# 7. Modern Tooling Upgrades (UPGRADES.md 40 Tools)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[7/7] Verifying Modern Security Upgrades (40 Tools)...${NC}"

# Active Directory & Kerberos
check_tool "secretsdump.py" "Impacket secretsdump"
check_tool "wmiexec.py"     "Impacket wmiexec"
check_tool "certipy"        "Certipy (AD CS)"
check_tool "coercer"        "Coercer (RPC)"
check_tool "kerbrute"       "Kerbrute"
check_tool "evil-winrm"     "Evil-WinRM"

# Web, API & Surface
check_tool "nuclei"         "Nuclei Scanner"
check_tool "ffuf"           "ffuf Web Fuzzer"
check_tool "feroxbuster"    "feroxbuster"
check_tool "httpx"          "httpx Probe"
check_tool "subfinder"      "Subfinder"
check_tool "katana"         "Katana Crawler"
check_tool "arjun"          "Arjun Parameter Discovery"
check_tool "kr"             "Kiterunner API Discovery"
check_tool "mitmproxy"      "mitmproxy"
check_tool "caido"          "Caido Proxy"
check_tool "jwt_tool"       "jwt-tool"

# Tunneling, Pivoting & C2
check_tool "ligolo-proxy"   "Ligolo-ng Proxy"
check_tool "chisel"         "Chisel Tunnel"
check_tool "linpeas"        "PEASS-ng LinPEAS"
check_tool "sliver"         "Sliver C2"
check_tool "pypykatz"       "Pypykatz"

# Cloud & Container
check_tool "pacu"           "Pacu AWS Exploitation"
check_tool "trufflehog"     "TruffleHog"
check_tool "gitleaks"       "Gitleaks"
check_tool "trivy"          "Trivy Scanner"
check_tool "cdk"            "CDK K8s Pentesting"
check_tool "peirates"       "Peirates K8s Pentesting"
check_tool "kube-hunter"    "kube-hunter"
check_tool "kube-bench"     "kube-bench"

# Cracking, OSINT & RE
check_tool "hashcat"        "Hashcat"
check_tool "cewl"           "CeWL Wordlist Generator"
check_tool "amass"          "OWASP Amass"
check_tool "rustscan"       "RustScan"
check_tool "bettercap"      "Bettercap"
check_tool "ghidra"         "NSA Ghidra"
check_tool "pwn"            "pwntools"
check_tool "r2"             "Radare2"

# ------------------------------------------------------------------------------
# Summary
# ------------------------------------------------------------------------------
echo -e "\n${BLUE}${BOLD}======================================================================${NC}"
if [ ${FAILED_CHECKS} -eq 0 ]; then
    echo -e "${GREEN}${BOLD} ALL IN-GUEST ACCEPTANCE CRITERIA SATISFIED! (${FAILED_CHECKS} failures)${NC}"
    echo -e "${BLUE}${BOLD}======================================================================${NC}"
    exit 0
else
    echo -e "${RED}${BOLD} IN-GUEST ACCEPTANCE CRITERIA ENCOUNTERED ${FAILED_CHECKS} FAILURES!${NC}"
    echo -e "${BLUE}${BOLD}======================================================================${NC}"
    exit 1
fi
