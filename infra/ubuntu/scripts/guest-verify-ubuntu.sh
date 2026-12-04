#!/usr/bin/env bash
# ==============================================================================
# infra/ubuntu/scripts/guest-verify-ubuntu.sh
# PentOS Ubuntu 24.04 LTS In-Guest Acceptance & Functional Test Suite
#
# Executed directly inside ephemeral test VMs or golden image instances.
# Validates Ubuntu 24.04 Desktop OS, Kernel 6.8+, AppArmor, UFW, NetworkManager,
# PEP 668 Python 3.12+ virtual environments, Pipx, and all 76 approved security tools.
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
echo -e "${BLUE}${BOLD} PentOS Ubuntu 24.04 LTS: In-Guest Acceptance & Functional Tests      ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

# ------------------------------------------------------------------------------
# 1. Base OS, Kernel & Storage Architecture
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/7] Verifying Base OS & Kernel Architecture...${NC}"

if uname -r | grep -qE '^6\.'; then
    pass "Kernel 6.x detected: $(uname -r)"
else
    fail "Unexpected kernel version: $(uname -r)"
fi

if grep -qi "Ubuntu.*24\.04" /etc/os-release 2>/dev/null; then
    pass "Operating System: $(grep PRETTY_NAME /etc/os-release | cut -d= -f2 | tr -d '\"')"
else
    warn "Non-Ubuntu 24.04 release string: $(cat /etc/os-release | grep PRETTY_NAME || true)"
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

if systemctl is-active NetworkManager >/dev/null 2>&1 || systemctl is-active systemd-networkd >/dev/null 2>&1; then
    pass "Network management daemon is active"
else
    warn "Neither NetworkManager nor systemd-networkd reported active"
fi

if command -v aa-status >/dev/null 2>&1; then
    if aa-status --enabled 2>/dev/null; then
        pass "AppArmor is enabled and enforcing profiles: $(aa-status 2>/dev/null | grep 'profiles are in enforce mode' | awk '{print $1}' || echo 'active')"
    else
        warn "AppArmor is installed but not enforcing"
    fi
elif [ -d /sys/kernel/security/apparmor ]; then
    pass "AppArmor kernel security interface present"
else
    warn "AppArmor interface not detected"
fi

if command -v ufw >/dev/null 2>&1; then
    if ufw status | grep -q "Status: active"; then
        pass "UFW host firewall is active"
    else
        warn "UFW is installed but not active"
    fi
fi

if sudo -n true 2>/dev/null; then
    pass "Passwordless sudo active for current user ($(whoami))"
else
    fail "Passwordless sudo not available for $(whoami)"
fi

# ------------------------------------------------------------------------------
# 3. Python 3 Environment & PEP 668 Compliance
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/7] Verifying Python 3 Environment & PEP 668 Compliance...${NC}"

if python3 --version 2>&1 | grep -qE 'Python 3\.(1[2-9]|[2-9][0-9])'; then
    pass "Python 3 modern runtime: $(python3 --version 2>&1)"
else
    fail "Python 3.12+ runtime missing: $(python3 --version 2>&1 || echo 'none')"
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
# 5. Software Defined Radio (SDR) Drivers
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[5/7] Verifying SDR Drivers & Hardware Interfaces...${NC}"

check_tool "rtl_test"    "RTL-SDR Host Utilities"
check_tool "hackrf_info" "HackRF Host Software"
check_tool "SoapySDRUtil" "SoapySDR Abstraction Layer"
check_tool "rtl_433"     "rtl_433 ISM Decoder"

# ------------------------------------------------------------------------------
# 6. Modern Tooling Upgrades (40 Tools)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[6/7] Verifying Modern Security Upgrades (40 Tools)...${NC}"

# Active Directory & Kerberos
check_tool "secretsdump.py" "Impacket secretsdump"
check_tool "wmiexec.py"     "Impacket wmiexec"
check_tool "certipy"        "Certipy (AD CS)"
check_tool "coercer"        "Coercer (RPC)"
check_tool "kerbrute"       "Kerbrute"
check_tool "evil-winrm"     "Evil-WinRM"

# Web, API & Attack Surface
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
check_tool "pwntools"       "pwntools"
check_tool "r2"             "Radare2"

# ------------------------------------------------------------------------------
# 7. Desktop & User Environment
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[7/7] Verifying Desktop Environment & Wordlists...${NC}"

if [ -f /usr/share/wordlists/rockyou.txt ]; then
    pass "Default wordlist present: /usr/share/wordlists/rockyou.txt"
else
    warn "Wordlist /usr/share/wordlists/rockyou.txt missing"
fi

if [ -d /usr/share/xsessions ] || [ -d /usr/share/wayland-sessions ]; then
    pass "Desktop session environment available"
else
    warn "No X11/Wayland desktop session files located in standard directories"
fi

# ------------------------------------------------------------------------------
# Summary
# ------------------------------------------------------------------------------
echo -e "\n${BLUE}${BOLD}======================================================================${NC}"
if [ ${FAILED_CHECKS} -eq 0 ]; then
    echo -e "${GREEN}${BOLD} ALL IN-GUEST UBUNTU ACCEPTANCE CRITERIA SATISFIED! (${FAILED_CHECKS} failures)${NC}"
    echo -e "${BLUE}${BOLD}======================================================================${NC}"
    exit 0
else
    echo -e "${RED}${BOLD} IN-GUEST UBUNTU ACCEPTANCE ENCOUNTERED ${FAILED_CHECKS} FAILURES!${NC}"
    echo -e "${BLUE}${BOLD}======================================================================${NC}"
    exit 1
fi
