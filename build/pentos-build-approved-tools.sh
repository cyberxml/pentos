#!/usr/bin/env bash
# ==============================================================================
# pentos-build-approved-tools.sh
# PentOS RHEL 10 Selective Tool Installer Governed by ISO/ISSM Approvals
#
# Reads TOOL_APPROVALS.csv (columns: approved, name, tactic, purpose, source)
# and installs ONLY tools marked as approved (YES / TRUE).
# Any tool marked NO / REJECTED is omitted and recorded in the audit log.
#
# Usage:
#   ./build/pentos-build-approved-tools.sh [path/to/TOOL_APPROVALS.csv]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CSV_FILE="${1:-${ROOT_DIR}/TOOL_APPROVALS.csv}"

AUDIT_LOG="${ROOT_DIR}/infra/common/output/tool-approval-audit.log"
mkdir -p "$(dirname "${AUDIT_LOG}")"
mkdir -p /opt/pentos/apps /opt/pentos/payloads /opt/pentos/bin /opt/pentos/venvs 2>/dev/null || true
mkdir -p /usr/share/wordlists /usr/local/bin 2>/dev/null || true
which unzip >/dev/null 2>&1 || dnf install -y unzip tar 2>/dev/null || true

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
echo -e "${BLUE}${BOLD} PentOS RHEL 10: ISO/ISSM Approved Tooling Installation Engine        ${NC}"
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
PentOS RHEL 10 Tool Approval & Installation Audit Log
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

# Helper: download file with curl fallback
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
# Tool Installation Dispatch Table
# ------------------------------------------------------------------------------
install_tool() {
    local name="$1"
    local purpose="$2"
    local source="$3"

    case "${name,,}" in
        nmap)
            dnf install -y nmap 2>/dev/null || true
            ;;
        masscan)
            if [ -x "${SCRIPT_DIR}/pentos-build-masscan.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-masscan.sh"
            fi
            ;;
        john)
            if [ -x "${SCRIPT_DIR}/pentos-build-john.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-john.sh"
            fi
            ;;
        metasploit)
            if [ -x "${SCRIPT_DIR}/pentos-build-metasploit.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-metasploit.sh"
            fi
            ;;
        netexec)
            if [ -x "${SCRIPT_DIR}/pentos-build-netexec.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-netexec.sh"
            elif command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force netexec || true
            fi
            ;;
        zap)
            if [ -x "${SCRIPT_DIR}/pentos-build-zap.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-zap.sh"
            fi
            ;;
        gowitness)
            if [ -x "${SCRIPT_DIR}/pentos-build-gowitness.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-gowitness.sh"
            fi
            ;;
        nikto)
            dnf install -y nikto 2>/dev/null || true
            ;;
        wireshark)
            dnf install -y wireshark wireshark-qt 2>/dev/null || true
            ;;
        tshark)
            dnf install -y wireshark-cli 2>/dev/null || true
            ;;
        aircrack-ng)
            dnf install -y aircrack-ng 2>/dev/null || true
            ;;
        responder)
            dnf install -y pentos-responder 2>/dev/null || true
            ;;
        creddump)
            dnf install -y pentos-creddump 2>/dev/null || true
            ;;
        binwalk)
            cd "${APPS_DIR}"
            if [ ! -d "${APPS_DIR}/binwalk" ]; then
                git clone --depth 1 https://github.com/ReFirmLabs/binwalk.git "${APPS_DIR}/binwalk" 2>/dev/null || true
            fi
            if [ -d "/opt/pentos/venvs/pentos-sec" ]; then
                /opt/pentos/venvs/pentos-sec/bin/pip install --upgrade "${APPS_DIR}/binwalk" 2>/dev/null || true
                ln -sf /opt/pentos/venvs/pentos-sec/bin/binwalk /usr/local/bin/binwalk || true
            fi
            ;;
        corkscrew)
            cd "${APPS_DIR}"
            if [ ! -d "${APPS_DIR}/corkscrew" ]; then
                git clone --depth 1 https://github.com/elia/corkscrew.git "${APPS_DIR}/corkscrew" 2>/dev/null || true
            fi
            if [ -d "${APPS_DIR}/corkscrew" ]; then
                cd "${APPS_DIR}/corkscrew"
                gcc -Wall corkscrew.c -o corkscrew 2>/dev/null || true
                cp -f corkscrew /usr/local/bin/ 2>/dev/null || true
            fi
            ;;
        icmptunnel)
            cd "${APPS_DIR}"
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
            dnf install -y iodine-client iodine 2>/dev/null || true
            ;;
        gobuster)
            if command -v go >/dev/null 2>&1; then
                export GOPATH="/tmp/go"
                go install github.com/OJ/gobuster/v3@latest 2>/dev/null || true
                cp -f "${GOPATH}/bin/gobuster" /usr/local/bin/gobuster 2>/dev/null || true
                rm -rf "${GOPATH}"
            fi
            ;;
        hydra)
            dnf install -y hydra 2>/dev/null || true
            ;;
        sqlmap)
            dnf install -y sqlmap 2>/dev/null || true
            ;;
        socat)
            dnf install -y socat 2>/dev/null || true
            ;;
        netcat)
            dnf install -y nc 2>/dev/null || true
            ;;
        tcpdump)
            dnf install -y tcpdump 2>/dev/null || true
            ;;
        proxychains-ng)
            dnf install -y proxychains-ng 2>/dev/null || true
            ;;
        rockyou)
            if [ ! -f "${WORDLIST_DIR}/rockyou.txt" ]; then
                download_file "https://github.com/brannondorsey/naive-hashcat/releases/download/data/rockyou.txt" "${WORDLIST_DIR}/rockyou.txt" || true
            fi
            ;;
        gnuradio|rtl-sdr|hackrf|bladerf|airspy|soapysdr|gqrx|rtl_433|dump1090)
            if [ -x "${SCRIPT_DIR}/pentos-build-sdr.sh" ]; then
                "${SCRIPT_DIR}/pentos-build-sdr.sh"
            fi
            ;;
        bloodhound)
            mkdir -p "${APPS_DIR}/bloodhound-ce"
            cat << 'EOF' > "${BIN_DIR}/bloodhound-ce"
#!/usr/bin/env bash
echo "==> Starting BloodHound CE container stack via Podman/Docker..."
if command -v podman-compose >/dev/null 2>&1; then
    podman-compose -f /opt/pentos/apps/bloodhound-ce/docker-compose.yml "$@"
elif command -v docker-compose >/dev/null 2>&1; then
    docker-compose -f /opt/pentos/apps/bloodhound-ce/docker-compose.yml "$@"
fi
EOF
            chmod +x "${BIN_DIR}/bloodhound-ce"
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
            if command -v gem >/dev/null 2>&1; then
                gem install evil-winrm || true
            fi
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
            install_gh_tar "jpillora/chisel" "chisel_.*_linux_amd64.gz" "chisel" || true
            ;;
        peass-ng)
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
        havoc)
            if [ ! -d "${APPS_DIR}/havoc" ]; then
                git clone --depth 1 https://github.com/HavocFramework/Havoc.git "${APPS_DIR}/havoc" 2>/dev/null || true
            fi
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
            install_gh_tar "cdk-team/CDK" "cdk_linux_amd64.tar.gz" "cdk_linux_amd64" "${PAYLOADS_DIR}/k8s/cdk" || true
            ;;
        peirates)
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
            dnf install -y hashcat 2>/dev/null || true
            ;;
        seclists)
            if [ ! -d "/usr/share/seclists" ]; then
                git clone --depth 1 https://github.com/danielmiessler/SecLists.git /usr/share/seclists 2>/dev/null || true
            fi
            ;;
        cewl)
            if command -v gem >/dev/null 2>&1; then
                gem install cewl || true
            fi
            ;;
        amass)
            install_gh_zip "owasp-amass/amass" "amass_Linux_amd64.zip" "amass" || true
            ;;
        rustscan)
            install_gh_tar "RustScan/RustScan" "rustscan_.*_amd64.tar.gz" "rustscan" || true
            ;;
        bettercap)
            install_gh_zip "bettercap/bettercap" "bettercap_linux_amd64_.*.zip" "bettercap" || true
            ;;
        ghidra)
            # Checked in pentos-build-upgrades.sh
            true
            ;;
        pwntools)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwntools || true
            fi
            ;;
        gef)
            mkdir -p "${APPS_DIR}/gef"
            download_file "https://raw.githubusercontent.com/hugsy/gef/dev/gef.py" "${APPS_DIR}/gef/gef.py" || true
            ;;
        radare2)
            dnf install -y radare2 2>/dev/null || true
            ;;
        dislocker)
            if ! dnf install -y dislocker 2>/dev/null; then
                mkdir -p "${APPS_DIR}/dislocker"
                if [ ! -d "${APPS_DIR}/dislocker/.git" ]; then
                    git clone --depth 1 https://github.com/Aorimn/dislocker.git "${APPS_DIR}/dislocker" 2>/dev/null || true
                    if [ -d "${APPS_DIR}/dislocker" ]; then
                        cmake -B "${APPS_DIR}/dislocker/build" -S "${APPS_DIR}/dislocker" 2>/dev/null || true
                        make -C "${APPS_DIR}/dislocker/build" -j"$(nproc)" 2>/dev/null || true
                        make -C "${APPS_DIR}/dislocker/build" install 2>/dev/null || true
                    fi
                fi
            fi
            ;;
        libbde)
            dnf install -y libbde libbde-utils 2>/dev/null || true
            ;;
        dnsmasq)
            dnf install -y dnsmasq 2>/dev/null || true
            ;;
        bitpixie)
            mkdir -p "${PAYLOADS_DIR}/boot/bitpixie"
            if [ ! -d "${PAYLOADS_DIR}/boot/bitpixie/.git" ]; then
                git clone --depth 1 https://github.com/martanne/bitpixie.git "${PAYLOADS_DIR}/boot/bitpixie" 2>/dev/null || true
            fi
            ;;
        hivex)
            dnf install -y hivex perl-hivex python3-hivex 2>/dev/null || true
            ;;
        flashrom)
            dnf install -y flashrom 2>/dev/null || true
            ;;
        minicom)
            dnf install -y minicom 2>/dev/null || true
            ;;
        jefferson)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force jefferson || true
            else
                pip3 install jefferson 2>/dev/null || true
            fi
            ;;
        squashfs-tools)
            dnf install -y squashfs-tools 2>/dev/null || true
            ;;
        efibootmgr)
            dnf install -y efibootmgr 2>/dev/null || true
            ;;
        tpmgenie)
            mkdir -p "${APPS_DIR}/tpmgenie"
            if [ ! -d "${APPS_DIR}/tpmgenie/.git" ]; then
                git clone --depth 1 https://github.com/nccgroup/TPMGenie.git "${APPS_DIR}/tpmgenie" 2>/dev/null || true
            fi
            ;;
        pico-tpmsniffer)
            mkdir -p "${PAYLOADS_DIR}/hardware/pico-tpmsniffer"
            if [ ! -d "${PAYLOADS_DIR}/hardware/pico-tpmsniffer/.git" ]; then
                git clone --depth 1 https://github.com/stacksmashing/pico-tpmsniffer.git "${PAYLOADS_DIR}/hardware/pico-tpmsniffer" 2>/dev/null || true
            fi
            ;;
        arp-scan)
            dnf install -y arp-scan 2>/dev/null || true
            ;;
        mitm6)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitm6 || true
            fi
            ;;
        pretender)
            install_gh_tar "RedTeamPentesting/pretender" "pretender_Linux_x86_64.tar.gz" "pretender" || true
            ;;
        snaffler)
            mkdir -p "${PAYLOADS_DIR}/windows/snaffler"
            download_file "https://github.com/SnaffCon/Snaffler/releases/latest/download/Snaffler.exe" "${PAYLOADS_DIR}/windows/snaffler/Snaffler.exe" || true
            ;;
        smbmap)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force smbmap || true
            else
                dnf install -y smbmap 2>/dev/null || true
            fi
            ;;
        bloodhound-python)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force bloodhound || true
            fi
            ;;
        pspy)
            mkdir -p "${PAYLOADS_DIR}/linux/pspy"
            download_file "https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64" "${PAYLOADS_DIR}/linux/pspy/pspy64" || true
            download_file "https://github.com/DominicBreuker/pspy/releases/latest/download/pspy32" "${PAYLOADS_DIR}/linux/pspy/pspy32" || true
            chmod +x "${PAYLOADS_DIR}/linux/pspy"/* 2>/dev/null || true
            ln -sf "${PAYLOADS_DIR}/linux/pspy/pspy64" "${BIN_DIR}/pspy" || true
            ;;
        unix-privesc-check)
            mkdir -p "${PAYLOADS_DIR}/linux/unix-privesc-check"
            download_file "https://raw.githubusercontent.com/pentestmonkey/unix-privesc-check/master/unix-privesc-check" "${PAYLOADS_DIR}/linux/unix-privesc-check/unix-privesc-check" || true
            chmod +x "${PAYLOADS_DIR}/linux/unix-privesc-check/unix-privesc-check" 2>/dev/null || true
            ln -sf "${PAYLOADS_DIR}/linux/unix-privesc-check/unix-privesc-check" "${BIN_DIR}/unix-privesc-check" || true
            ;;
        sshpass)
            dnf install -y sshpass 2>/dev/null || true
            ;;
        updog)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force updog || true
            fi
            ;;
        pwncat-cs)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwncat-cs || true
            fi
            ;;
        donut)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force donut-shellcode || true
            fi
            ;;
        openvas)
            if [ -f "/opt/pentos/build/pentos-build-openvas.sh" ]; then
                bash /opt/pentos/build/pentos-build-openvas.sh || true
            else
                dnf install -y openvas-scanner 2>/dev/null || true
            fi
            ;;
        wpscan)
            if command -v gem >/dev/null 2>&1; then
                gem install wpscan || true
            else
                dnf install -y rubygem-wpscan 2>/dev/null || true
            fi
            ;;
        dnsrecon)
            if command -v pipx >/dev/null 2>&1; then
                PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force dnsrecon || true
            fi
            ;;
        dnsenum)
            dnf install -y dnsenum 2>/dev/null || true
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
            echo "    [WARN] No specialized installer rule for '${name}'. Attempting DNF package..."
            dnf install -y "${name}" 2>/dev/null || true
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
echo -e "${BLUE}${BOLD} ISO/ISSM Tool Approval Build Audit Summary                           ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "  Total Tools Reviewed : ${BOLD}${TOTAL_COUNT}${NC}"
echo -e "  Approved & Installed : ${GREEN}${BOLD}${APPROVED_COUNT}${NC}"
echo -e "  Rejected & Omitted   : ${RED}${BOLD}${REJECTED_COUNT}${NC}"
echo -e "  Manifest Source      : ${BOLD}${CSV_FILE}${NC}"
echo -e "  Audit Log Generated  : ${BOLD}${AUDIT_LOG}${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"
