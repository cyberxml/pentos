#!/usr/bin/env bash
# ==============================================================================
# build/pentos-ubuntu-build-approved-tools.sh
# PentOS Ubuntu 24.04 LTS Selective Tool Installer Governed by ISO/ISSM Approvals
#
# Reads TOOL_APPROVALS.csv (columns: approved, name, tactic, purpose, source)
# and installs ONLY tools marked as approved (YES / TRUE) using Ubuntu APT,
# Debian binary packaging, PEP 668 virtualenvs, and pipx isolation.
# Any tool marked NO / REJECTED is omitted and recorded in the audit log.
#
# Usage:
#   ./build/pentos-ubuntu-build-approved-tools.sh [path/to/TOOL_APPROVALS.csv]
# ==============================================================================

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CSV_FILE="${1:-${ROOT_DIR}/TOOL_APPROVALS.csv}"

AUDIT_LOG="${ROOT_DIR}/infra/common/output/tool-approval-audit-ubuntu.log"
mkdir -p "$(dirname "${AUDIT_LOG}")"
mkdir -p /opt/pentos/apps /opt/pentos/payloads /opt/pentos/bin /opt/pentos/venvs /opt/pentos/debbuild 2>/dev/null || true
mkdir -p /usr/share/wordlists /usr/local/bin 2>/dev/null || true

APPS_DIR="/opt/pentos/apps"
PAYLOADS_DIR="/opt/pentos/payloads"
WORDLIST_DIR="/usr/share/wordlists"
BIN_DIR="/usr/local/bin"
PIPX_HOME="/opt/pentos/pipx"
PIPX_BIN_DIR="/usr/local/bin"
VENV_PATH="/opt/pentos/venvs/pentos-sec"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} PentOS Ubuntu 24.04: ISO/ISSM Approved Tooling Installation Engine   ${NC}"
echo -e "${BLUE}${BOLD} Manifest: ${CSV_FILE}${NC}"
echo -e "${BLUE}${BOLD} Audit Log: ${AUDIT_LOG}${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

if [ ! -f "${CSV_FILE}" ]; then
    echo -e "${RED}ERROR: Tool approval manifest not found: ${CSV_FILE}${NC}"
    exit 1
fi

# Initialize Audit Log Header
cat << EOF > "${AUDIT_LOG}"
======================================================================
PentOS Ubuntu 24.04 Tool Approval & Installation Audit Log
Execution Date: $(date -u +"%Y-%m-%dT%H:%M:%SZ")
Manifest: ${CSV_FILE}
Operator: $(whoami)
======================================================================
STATUS       | TOOL NAME            | MITRE ATT&CK TACTICS                     | PURPOSE / DESCRIPTION
-----------------------------------------------------------------------------------------------------------------------------
EOF

APPROVED_COUNT=0
REJECTED_COUNT=0
TOTAL_COUNT=0

# Helper: download file with curl
download_file() {
    local url="$1"
    local output="$2"
    if curl -fsSL --connect-timeout 15 --max-time 180 "$url" -o "$output" 2>/dev/null; then
        return 0
    else
        return 1
    fi
}

# Helper: install binary from GitHub tar.gz release
install_gh_tar() {
    local repo="$1"
    local pattern="$2"
    local bin_name="$3"
    local dest="${4:-/usr/local/bin/$bin_name}"
    
    local tmp_dir
    tmp_dir="$(mktemp -d)"
    local tag_url="https://api.github.com/repos/${repo}/releases/latest"
    local tar_url
    tar_url="$(curl -fsSL "$tag_url" 2>/dev/null | grep -i "browser_download_url.*${pattern}" | head -n 1 | cut -d '"' -f 4 || true)"
    
    if [ -n "$tar_url" ] && download_file "$tar_url" "${tmp_dir}/archive.tar.gz"; then
        tar -xzf "${tmp_dir}/archive.tar.gz" -C "${tmp_dir}" 2>/dev/null || true
        local found_bin
        found_bin="$(find "${tmp_dir}" -type f -name "${bin_name}" | head -n 1 || true)"
        if [ -n "$found_bin" ]; then
            cp -f "$found_bin" "$dest"
            chmod +x "$dest"
            rm -rf "${tmp_dir}"
            return 0
        fi
    fi
    rm -rf "${tmp_dir}"
    return 1
}

# Helper: install binary from GitHub zip release
install_gh_zip() {
    local repo="$1"
    local pattern="$2"
    local bin_name="$3"
    local dest="${4:-/usr/local/bin/$bin_name}"
    
    local tmp_dir
    tmp_dir="$(mktemp -d)"
    local tag_url="https://api.github.com/repos/${repo}/releases/latest"
    local zip_url
    zip_url="$(curl -fsSL "$tag_url" 2>/dev/null | grep -i "browser_download_url.*${pattern}" | head -n 1 | cut -d '"' -f 4 || true)"
    
    if [ -n "$zip_url" ] && download_file "$zip_url" "${tmp_dir}/archive.zip"; then
        unzip -q -o "${tmp_dir}/archive.zip" -d "${tmp_dir}" 2>/dev/null || true
        local found_bin
        found_bin="$(find "${tmp_dir}" -type f -name "${bin_name}" | head -n 1 || true)"
        if [ -n "$found_bin" ]; then
            cp -f "$found_bin" "$dest"
            chmod +x "$dest"
            rm -rf "${tmp_dir}"
            return 0
        fi
    fi
    rm -rf "${tmp_dir}"
    return 1
}

# Python helper script to parse CSV into TSV
PARSE_SCRIPT=$(cat << 'PYEOF'
import csv
import sys

csv_file = sys.argv[1]
with open(csv_file, mode='r', newline='', encoding='utf-8') as f:
    reader = csv.DictReader(f)
    for row in reader:
        approved = row.get('approved', '').strip()
        name = row.get('name', '').strip()
        tactic = row.get('tactic', '').strip().replace('\t', ' ')
        purpose = row.get('purpose', '').strip().replace('\t', ' ')
        source = row.get('source', '').strip().replace('\t', ' ')
        print(f"{approved}\t{name}\t{tactic}\t{purpose}\t{source}")
PYEOF
)

# ------------------------------------------------------------------------------
# Tool Installation Dispatch Table (Ubuntu APT & Binary Packaging)
# ------------------------------------------------------------------------------
install_tool() {
    local name="$1"
    local purpose="$2"
    local source="$3"

    case "${name,,}" in
        nmap)
            apt-get install -y --no-install-recommends nmap 2>/dev/null || true
            ;;
        masscan)
            if [ ! -d "${APPS_DIR}/masscan" ]; then
                git clone --depth 1 https://github.com/robertdavidgraham/masscan.git "${APPS_DIR}/masscan" 2>/dev/null || true
            fi
            if [ -d "${APPS_DIR}/masscan" ]; then
                cd "${APPS_DIR}/masscan"
                make CC=gcc CFLAGS="-g -O3 -Wall -std=gnu99 -Wno-error=implicit-function-declaration -Wno-error=implicit-int" -j"$(nproc)" 2>/dev/null || true
                make install 2>/dev/null || true
                setcap cap_net_raw=eip /usr/bin/masscan 2>/dev/null || setcap cap_net_raw=eip /usr/local/bin/masscan 2>/dev/null || true
            fi
            ;;
        john)
            if [ ! -d "${APPS_DIR}/john" ]; then
                git clone --depth 1 https://github.com/openwall/john.git -b bleeding-jumbo "${APPS_DIR}/john" 2>/dev/null || true
            fi
            if [ -d "${APPS_DIR}/john/src" ]; then
                cd "${APPS_DIR}/john/src"
                ./configure --enable-openmp CFLAGS="-O3 -Wall -Wno-deprecated-declarations" 2>/dev/null || true
                make -sj"$(nproc)" 2>/dev/null || true
                cat << 'JOHNEOF' > /usr/local/bin/john
#!/usr/bin/env bash
set -e
if [ "$#" -eq 0 ] || [ "$1" = "--version" ] || [ "$1" = "-version" ]; then
    /opt/pentos/apps/john/run/john 2>&1 | head -n 1
    exit 0
fi
JOHN_HOME=/opt/pentos/apps/john/run exec /opt/pentos/apps/john/run/john "$@"
JOHNEOF
                chmod 0755 /usr/local/bin/john
                ln -sf "${APPS_DIR}/john/run/john.conf" /usr/local/bin/john.conf 2>/dev/null || true
                ln -sf "${APPS_DIR}/john/run/password.lst" /usr/local/bin/password.lst 2>/dev/null || true
                chgrp -hR pentester "${APPS_DIR}/john" 2>/dev/null || true
                chmod 750 "${APPS_DIR}/john" 2>/dev/null || true
                chmod 770 "${APPS_DIR}/john/run" 2>/dev/null || true
            fi
            ;;
        metasploit)
            curl -fsSL https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb -o /tmp/msfinstall
            chmod 755 /tmp/msfinstall
            /tmp/msfinstall 2>/dev/null || true
            rm -f /tmp/msfinstall
            cat << 'MSFEOF' > /etc/profile.d/pentos-metasploit.sh
# PentOS Metasploit Path Configuration
if [ -d /opt/metasploit-framework/bin ]; then
    export PATH="${PATH}:/opt/metasploit-framework/bin"
fi
MSFEOF
            chmod 0644 /etc/profile.d/pentos-metasploit.sh
            ln -sf /opt/metasploit-framework/bin/msfconsole /usr/local/bin/msfconsole 2>/dev/null || true
            ;;
        netexec)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force git+https://github.com/Pennyw0rth/NetExec 2>/dev/null || true
                ln -sf /usr/local/bin/nxc /usr/local/bin/netexec 2>/dev/null || true
            fi
            ;;
        zap)
            mkdir -p "${APPS_DIR}/zap"
            if download_file "https://github.com/zaproxy/zaproxy/releases/download/v2.16.0/ZAP_2.16.0_Linux.tar.gz" /tmp/zap.tar.gz; then
                tar -xzf /tmp/zap.tar.gz -C "${APPS_DIR}/zap" --strip-components=1 2>/dev/null || true
                rm -f /tmp/zap.tar.gz
                chmod +x "${APPS_DIR}/zap/zap.sh" 2>/dev/null || true
                ln -sf "${APPS_DIR}/zap/zap.sh" /usr/local/bin/zap 2>/dev/null || true
            fi
            ;;
        gowitness)
            download_file "https://github.com/sensepost/gowitness/releases/download/2.5.1/gowitness-2.5.1-linux-amd64" /usr/local/bin/gowitness || true
            chmod +x /usr/local/bin/gowitness 2>/dev/null || true
            ;;
        nikto)
            if [ ! -d "${APPS_DIR}/nikto" ]; then
                git clone --depth 1 https://github.com/sullo/nikto.git "${APPS_DIR}/nikto" 2>/dev/null || true
            fi
            if [ -f "${APPS_DIR}/nikto/program/nikto.pl" ]; then
                chmod +x "${APPS_DIR}/nikto/program/nikto.pl"
                ln -sf "${APPS_DIR}/nikto/program/nikto.pl" /usr/local/bin/nikto 2>/dev/null || true
            fi
            ;;
        wireshark)
            apt-get install -y --no-install-recommends wireshark wireshark-qt 2>/dev/null || true
            ;;
        tshark)
            apt-get install -y --no-install-recommends tshark 2>/dev/null || true
            ;;
        aircrack-ng)
            apt-get install -y --no-install-recommends aircrack-ng 2>/dev/null || true
            ;;
        responder)
            if [ ! -d "${APPS_DIR}/responder" ]; then
                git clone --depth 1 https://github.com/SpiderLabs/Responder.git "${APPS_DIR}/responder" 2>/dev/null || true
            fi
            if [ -f "${APPS_DIR}/responder/Responder.py" ]; then
                chmod +x "${APPS_DIR}/responder/Responder.py"
                ln -sf "${APPS_DIR}/responder/Responder.py" /usr/local/bin/responder 2>/dev/null || true
            fi
            ;;
        creddump)
            if [ ! -d "${APPS_DIR}/creddump" ]; then
                git clone --depth 1 https://github.com/Neohapsis/creddump7.git "${APPS_DIR}/creddump" 2>/dev/null || true
            fi
            if [ -d "${APPS_DIR}/creddump" ]; then
                chmod +x "${APPS_DIR}/creddump"/*.py 2>/dev/null || true
                ln -sf "${APPS_DIR}/creddump/pwdump.py" /usr/local/bin/pwdump 2>/dev/null || true
                ln -sf "${APPS_DIR}/creddump/cachedump.py" /usr/local/bin/cachedump 2>/dev/null || true
                ln -sf "${APPS_DIR}/creddump/lsadump.py" /usr/local/bin/lsadump 2>/dev/null || true
            fi
            ;;
        binwalk)
            if [ ! -d "${APPS_DIR}/binwalk" ]; then
                git clone --depth 1 https://github.com/ReFirmLabs/binwalk.git "${APPS_DIR}/binwalk" 2>/dev/null || true
            fi
            if [ -d "${VENV_PATH}" ]; then
                "${VENV_PATH}/bin/pip" install --upgrade "${APPS_DIR}/binwalk" 2>/dev/null || true
                ln -sf "${VENV_PATH}/bin/binwalk" /usr/local/bin/binwalk 2>/dev/null || true
            fi
            ;;
        corkscrew)
            apt-get install -y --no-install-recommends corkscrew 2>/dev/null || true
            ;;
        icmptunnel)
            if [ ! -d "${APPS_DIR}/icmptunnel" ]; then
                git clone --depth 1 https://github.com/jamesbarlow/icmptunnel.git "${APPS_DIR}/icmptunnel" 2>/dev/null || true
            fi
            if [ -d "${APPS_DIR}/icmptunnel" ]; then
                cd "${APPS_DIR}/icmptunnel"
                make -j"$(nproc)" 2>/dev/null || true
                cp -f icmptunnel /usr/local/bin/ 2>/dev/null || true
            fi
            ;;
        iodine)
            apt-get install -y --no-install-recommends iodine 2>/dev/null || true
            ;;
        gobuster)
            apt-get install -y --no-install-recommends gobuster 2>/dev/null || true
            ;;
        hydra)
            apt-get install -y --no-install-recommends hydra 2>/dev/null || true
            ;;
        sqlmap)
            apt-get install -y --no-install-recommends sqlmap 2>/dev/null || true
            ;;
        socat)
            apt-get install -y --no-install-recommends socat 2>/dev/null || true
            ;;
        netcat)
            apt-get install -y --no-install-recommends netcat-openbsd 2>/dev/null || true
            ;;
        tcpdump)
            apt-get install -y --no-install-recommends tcpdump 2>/dev/null || true
            ;;
        proxychains-ng)
            apt-get install -y --no-install-recommends proxychains4 2>/dev/null || true
            ;;
        rockyou)
            if [ ! -f "${WORDLIST_DIR}/rockyou.txt" ]; then
                download_file "https://github.com/brannondorsey/naive-hashcat/releases/download/data/rockyou.txt" "${WORDLIST_DIR}/rockyou.txt" || true
            fi
            ;;
        gnuradio|rtl-sdr|hackrf|bladerf|airspy|soapysdr|gqrx|rtl_433|dump1090)
            apt-get install -y --no-install-recommends rtl-sdr hackrf gnuradio soapysdr-tools rtl-433 2>/dev/null || true
            ;;
        bloodhound)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force bloodhound || true
            fi
            ;;
        impacket)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force impacket || true
            fi
            ;;
        certipy)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force certipy-ad || true
            fi
            ;;
        coercer)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force coercer || true
            fi
            ;;
        kerbrute)
            download_file "https://github.com/ropnop/kerbrute/releases/latest/download/kerbrute_linux_amd64" "${BIN_DIR}/kerbrute" || true
            chmod +x "${BIN_DIR}/kerbrute" 2>/dev/null || true
            ;;
        evil-winrm)
            apt-get install -y --no-install-recommends ruby-full 2>/dev/null || true
            gem install evil-winrm 2>/dev/null || true
            ;;
        pkinittools)
            if [ ! -d "${APPS_DIR}/PKINITtools" ]; then
                git clone --depth 1 https://github.com/dirkjanm/PKINITtools.git "${APPS_DIR}/PKINITtools" 2>/dev/null || true
            fi
            ;;
        nuclei)
            install_gh_zip "projectdiscovery/nuclei" "nuclei_.*_linux_amd64.zip" "nuclei" || true
            ;;
        ffuf)
            install_gh_tar "ffuf/ffuf" "ffuf_.*_linux_amd64.tar.gz" "ffuf" || true
            ;;
        feroxbuster)
            install_gh_tar "epi052/feroxbuster" ".*linux.*feroxbuster.tar.gz" "feroxbuster" || true
            ;;
        httpx)
            install_gh_zip "projectdiscovery/httpx" "httpx_.*_linux_amd64.zip" "httpx" || true
            ;;
        subfinder)
            install_gh_zip "projectdiscovery/subfinder" "subfinder_.*_linux_amd64.zip" "subfinder" || true
            ;;
        katana)
            install_gh_zip "projectdiscovery/katana" "katana_.*_linux_amd64.zip" "katana" || true
            ;;
        arjun)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force arjun || true
            fi
            ;;
        kiterunner)
            install_gh_tar "assetnote/kiterunner" "kiterunner_.*_linux_amd64.tar.gz" "kr" || true
            ;;
        mitmproxy)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitmproxy || true
            fi
            ;;
        caido)
            install_gh_tar "caido/caido" "caido-cli-.*-linux-x86_64.tar.gz" "caido-cli" "${BIN_DIR}/caido" || true
            ;;
        jwt-tool)
            if [ ! -d "${APPS_DIR}/jwt_tool" ]; then
                git clone --depth 1 https://github.com/ticarpi/jwt_tool.git "${APPS_DIR}/jwt_tool" 2>/dev/null || true
            fi
            ;;
        ligolo-ng)
            install_gh_tar "tnpitsecurity/ligolo-ng" "ligolo-ng_proxy_.*_linux_amd64.tar.gz" "proxy" "${BIN_DIR}/ligolo-proxy" || true
            ;;
        chisel)
            download_file "https://github.com/jpillora/chisel/releases/download/v1.10.1/chisel_1.10.1_linux_amd64.gz" /tmp/chisel.gz || true
            if [ -f /tmp/chisel.gz ]; then
                gunzip -c /tmp/chisel.gz > /usr/local/bin/chisel && chmod +x /usr/local/bin/chisel
                rm -f /tmp/chisel.gz
            fi
            ;;
        peass-ng)
            mkdir -p "${PAYLOADS_DIR}/peass"
            download_file "https://github.com/peass-ng/PEASS-ng/releases/latest/download/linpeas.sh" "${PAYLOADS_DIR}/peass/linpeas.sh" || true
            download_file "https://github.com/peass-ng/PEASS-ng/releases/latest/download/winPEASx64.exe" "${PAYLOADS_DIR}/peass/winPEASx64.exe" || true
            chmod +x "${PAYLOADS_DIR}/peass/linpeas.sh" 2>/dev/null || true
            ln -sf "${PAYLOADS_DIR}/peass/linpeas.sh" "${BIN_DIR}/linpeas" || true
            ;;
        sliver)
            mkdir -p "${APPS_DIR}/sliver"
            download_file "https://github.com/BishopFox/sliver/releases/latest/download/sliver-server_linux" "${APPS_DIR}/sliver/sliver-server" || true
            download_file "https://github.com/BishopFox/sliver/releases/latest/download/sliver-client_linux" "${APPS_DIR}/sliver/sliver" || true
            chmod +x "${APPS_DIR}/sliver"/* 2>/dev/null || true
            ln -sf "${APPS_DIR}/sliver/sliver" "${BIN_DIR}/sliver" || true
            ;;
        pypykatz)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pypykatz || true
            fi
            ;;
        pacu)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pacu || true
            fi
            ;;
        trufflehog)
            install_gh_tar "trufflesecurity/trufflehog" "trufflehog_.*_linux_amd64.tar.gz" "trufflehog" || true
            ;;
        gitleaks)
            install_gh_tar "gitleaks/gitleaks" "gitleaks_.*_linux_x64.tar.gz" "gitleaks" || true
            ;;
        trivy)
            install_gh_tar "aquasecurity/trivy" "trivy_.*_Linux-64bit.tar.gz" "trivy" || true
            ;;
        cdk)
            mkdir -p "${PAYLOADS_DIR}/k8s"
            install_gh_tar "cdk-team/CDK" "cdk_linux_amd64.tar.gz" "cdk_linux_amd64" "${PAYLOADS_DIR}/k8s/cdk" || true
            ;;
        peirates)
            mkdir -p "${PAYLOADS_DIR}/k8s"
            install_gh_tar "inguardians/peirates" "peirates-linux-amd64.tar.xz" "peirates-linux-amd64" "${PAYLOADS_DIR}/k8s/peirates" || true
            ;;
        kube-hunter)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force kube-hunter || true
            fi
            ;;
        kube-bench)
            install_gh_tar "aquasecurity/kube-bench" "kube-bench_.*_linux_amd64.tar.gz" "kube-bench" || true
            ;;
        hashcat)
            apt-get install -y --no-install-recommends hashcat 2>/dev/null || true
            ;;
        seclists)
            if [ ! -d "/usr/share/seclists" ]; then
                git clone --depth 1 https://github.com/danielmiessler/SecLists.git /usr/share/seclists 2>/dev/null || true
            fi
            ;;
        cewl)
            apt-get install -y --no-install-recommends cewl 2>/dev/null || true
            ;;
        amass)
            install_gh_zip "owasp-amass/amass" "amass_Linux_amd64.zip" "amass" || true
            ;;
        rustscan)
            download_file "https://github.com/bee-san/RustScan/releases/download/2.3.0/rustscan-2.3.0-x86_64-linux.zip" /tmp/rustscan.zip || true
            if [ -f /tmp/rustscan.zip ]; then
                unzip -q -j /tmp/rustscan.zip "*/rustscan" -d /usr/local/bin/ 2>/dev/null || true
                chmod +x /usr/local/bin/rustscan
                rm -f /tmp/rustscan.zip
            fi
            ;;
        bettercap)
            download_file "https://github.com/bettercap/bettercap/releases/download/v2.42.0/bettercap_linux_amd64.zip" /tmp/bettercap.zip || true
            if [ -f /tmp/bettercap.zip ]; then
                unzip -q /tmp/bettercap.zip bettercap -d /usr/local/bin/ 2>/dev/null || true
                chmod +x /usr/local/bin/bettercap
                rm -f /tmp/bettercap.zip
            fi
            ;;
        pwntools)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwntools || true
            fi
            ;;
        radare2)
            apt-get install -y --no-install-recommends radare2 2>/dev/null || true
            ;;
        dnsmasq)
            apt-get install -y --no-install-recommends dnsmasq 2>/dev/null || true
            ;;
        minicom)
            apt-get install -y --no-install-recommends minicom 2>/dev/null || true
            ;;
        flashrom)
            apt-get install -y --no-install-recommends flashrom 2>/dev/null || true
            ;;
        arp-scan)
            apt-get install -y --no-install-recommends arp-scan 2>/dev/null || true
            ;;
        squashfs-tools)
            apt-get install -y --no-install-recommends squashfs-tools 2>/dev/null || true
            ;;
        efibootmgr)
            apt-get install -y --no-install-recommends efibootmgr 2>/dev/null || true
            ;;
        sshpass)
            apt-get install -y --no-install-recommends sshpass 2>/dev/null || true
            ;;
        mitm6)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitm6 || true
            fi
            ;;
        pretender)
            install_gh_tar "RedTeamPentesting/pretender" "pretender_Linux_x86_64.tar.gz" "pretender" || true
            ;;
        smbmap)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force smbmap || true
            else
                apt-get install -y --no-install-recommends smbmap 2>/dev/null || true
            fi
            ;;
        pspy)
            mkdir -p "${PAYLOADS_DIR}/linux/pspy"
            download_file "https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64" "${PAYLOADS_DIR}/linux/pspy/pspy64" || true
            chmod +x "${PAYLOADS_DIR}/linux/pspy"/* 2>/dev/null || true
            ln -sf "${PAYLOADS_DIR}/linux/pspy/pspy64" "${BIN_DIR}/pspy" || true
            ;;
        openvas)
            apt-get install -y --no-install-recommends openvas-scanner 2>/dev/null || true
            ;;
        wpscan)
            apt-get install -y --no-install-recommends wpscan 2>/dev/null || true
            ;;
        dnsrecon)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force dnsrecon || true
            else
                apt-get install -y --no-install-recommends dnsrecon 2>/dev/null || true
            fi
            ;;
        dnsenum)
            apt-get install -y --no-install-recommends dnsenum 2>/dev/null || true
            ;;
        recon-ng)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force recon-ng || true
            elif [ -d "${APPS_DIR}" ]; then
                git clone --depth 1 https://github.com/lanmaster53/recon-ng.git "${APPS_DIR}/recon-ng" 2>/dev/null || true
                ln -sf "${APPS_DIR}/recon-ng/recon-ng" "${BIN_DIR}/recon-ng" 2>/dev/null || true
            fi
            ;;
        setoolkit)
            if [ -d "${APPS_DIR}" ]; then
                git clone --depth 1 https://github.com/trustedsec/social-engineer-toolkit.git "${APPS_DIR}/setoolkit" 2>/dev/null || true
                if [ -f "${APPS_DIR}/setoolkit/setoolkit" ]; then
                    chmod +x "${APPS_DIR}/setoolkit/setoolkit"
                    ln -sf "${APPS_DIR}/setoolkit/setoolkit" "${BIN_DIR}/setoolkit" 2>/dev/null || true
                fi
            fi
            ;;
        newman)
            if command -v npm >/dev/null 2>&1; then
                npm install -g newman 2>/dev/null || true
            fi
            ;;
        *)
            echo "    [WARN] No specialized installer rule for '${name}'. Attempting APT package..."
            apt-get install -y --no-install-recommends "${name}" 2>/dev/null || true
            ;;
    esac
}

# ------------------------------------------------------------------------------
# Process CSV Rows
# ------------------------------------------------------------------------------
while IFS=$'\t' read -r approved name tactic purpose source; do
    [ -z "${name}" ] && continue
    TOTAL_COUNT=$((TOTAL_COUNT + 1))

    # Evaluate approval status (case-insensitive check for YES, TRUE, 1, APPROVED)
    case "${approved,,}" in
        yes|true|1|approved)
            echo -e "${GREEN}[ APPROVED ]${NC} Installing ${BOLD}${name}${NC} [${tactic}] (${purpose})"
            install_tool "${name}" "${purpose}" "${source}"
            printf "APPROVED     | %-20s | %-40s | %s\n" "${name}" "${tactic}" "${purpose}" >> "${AUDIT_LOG}"
            APPROVED_COUNT=$((APPROVED_COUNT + 1))
            ;;
        *)
            echo -e "${RED}[ REJECTED ]${NC} Skipping ${BOLD}${name}${NC} [${tactic}] (ISO/ISSM rejected: '${approved}')"
            printf "REJECTED     | %-20s | %-40s | %s\n" "${name}" "${tactic}" "${purpose}" >> "${AUDIT_LOG}"
            REJECTED_COUNT=$((REJECTED_COUNT + 1))
            ;;
    esac
done < <(python3 -c "$PARSE_SCRIPT" "${CSV_FILE}")

# Set permissions
chgrp -hR pentester "${APPS_DIR}" "${PAYLOADS_DIR}" "${WORDLIST_DIR}" 2>/dev/null || true
chmod -R 775 "${APPS_DIR}" "${PAYLOADS_DIR}" 2>/dev/null || true

# Summary Report
cat << EOF >> "${AUDIT_LOG}"
----------------------------------------------------------------------
Summary: Total=${TOTAL_COUNT}, Approved=${APPROVED_COUNT}, Rejected=${REJECTED_COUNT}
======================================================================
EOF

echo ""
echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} ISO/ISSM Tool Approval Build Audit Summary (Ubuntu 24.04)            ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "  Total Tools Reviewed : ${BOLD}${TOTAL_COUNT}${NC}"
echo -e "  Approved & Installed : ${GREEN}${BOLD}${APPROVED_COUNT}${NC}"
echo -e "  Rejected & Omitted   : ${RED}${BOLD}${REJECTED_COUNT}${NC}"
echo -e "  Manifest Source      : ${BOLD}${CSV_FILE}${NC}"
echo -e "  Audit Log Generated  : ${BOLD}${AUDIT_LOG}${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"
