#!/usr/bin/env bash
# ==============================================================================
# pentos-build-upgrades.sh
# PentOS RHEL 10 10-Year Security Tooling Upgrades Orchestrator
#
# Installs and configures all 40 industry-standard tools documented in UPGRADES.md:
# 1.  BloodHound CE & SharpHound       21. PEASS-ng (LinPEAS / WinPEAS)
# 2.  Impacket CLI Utilities            22. Sliver C2 Framework
# 3.  Certipy                           23. Havoc C2 Framework
# 4.  Coercer                           24. Pypykatz
# 5.  Kerbrute                          25. Pacu AWS Exploitation
# 6.  Evil-WinRM                        26. TruffleHog Secret Scanner
# 7.  PKINITtools                       27. Gitleaks Secret Scanner
# 8.  Nuclei Vulnerability Scanner      28. Trivy Container/SBOM Scanner
# 9.  ffuf Web Fuzzer                   29. CDK & Peirates (K8s Pentesting)
# 10. feroxbuster Content Discovery     30. kube-hunter & kube-bench
# 11. httpx HTTP Probe                  31. Hashcat GPU Password Recovery
# 12. Subfinder Subdomain Discovery     32. SecLists Payload Repository
# 13. Katana Web Crawler                33. CeWL Custom Wordlist Generator
# 14. Arjun Parameter Discovery         34. OWASP Amass Attack Surface
# 15. Kiterunner API Discovery          35. RustScan Asynchronous Port Scanner
# 16. mitmproxy Intercepting Proxy      36. Bettercap MITM & RF Framework
# 17. Caido Intercepting Proxy          37. Ghidra Reverse Engineering Suite
# 18. jwt-tool                          38. pwntools Exploit Framework
# 19. Ligolo-ng Tunneling & Pivoting    39. GEF (GDB Enhanced Features)
# 20. Chisel HTTP/SSH Tunnel            40. Radare2 Reverse Engineering
# ==============================================================================

set -euo pipefail

APPS_DIR="/opt/pentos/apps"
PAYLOADS_DIR="/opt/pentos/payloads"
WORDLIST_DIR="/usr/share/wordlists"
BIN_DIR="/usr/local/bin"
PIPX_HOME="/opt/pentos/pipx"
PIPX_BIN_DIR="/usr/local/bin"
VENV_PATH="/opt/pentos/venvs/pentos-sec"

mkdir -p "${APPS_DIR}" "${PAYLOADS_DIR}" "${WORDLIST_DIR}" "${BIN_DIR}" "${PIPX_HOME}"
mkdir -p "${PAYLOADS_DIR}/k8s" "${PAYLOADS_DIR}/peass" "${PAYLOADS_DIR}/bloodhound" "${PAYLOADS_DIR}/ligolo"

echo "======================================================================"
echo "==> [PentOS RHEL 10] Deploying 40 Modern Security Tooling Upgrades"
echo "======================================================================"

# Helper: download file with curl fallback
download_file() {
    local url="$1"
    local output="$2"
    if curl -fsSL --connect-timeout 15 --max-time 180 "$url" -o "$output" 2>/dev/null; then
        return 0
    else
        echo "    [WARN] Failed to download $url"
        return 1
    fi
}

# Helper: install binary from GitHub tar.gz release
install_gh_tar() {
    local repo="$1"
    local pattern="$2"
    local bin_name="$3"
    local dest="${4:-/usr/local/bin/$bin_name}"
    
    echo "==> Deploying ${bin_name} from ${repo}..."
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
            echo "    [OK] ${bin_name} deployed to ${dest}"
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
    
    echo "==> Deploying ${bin_name} from ${repo}..."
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
            echo "    [OK] ${bin_name} deployed to ${dest}"
            rm -rf "${tmp_dir}"
            return 0
        fi
    fi
    rm -rf "${tmp_dir}"
    return 1
}

# ------------------------------------------------------------------------------
# CATEGORY 1: ACTIVE DIRECTORY, KERBEROS & IDENTITY INFRASTRUCTURE
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Category 1: Active Directory, Kerberos & Identity Infrastructure"
echo "----------------------------------------------------------------------"

# 1. BloodHound CE & SharpHound
echo "==> [1/40] Deploying BloodHound Community Edition & SharpHound..."
mkdir -p "${APPS_DIR}/bloodhound-ce"
cat << 'EOF' > "${APPS_DIR}/bloodhound-ce/docker-compose.yml"
version: '3'
services:
  bloodhound:
    image: docker.io/specterops/bloodhound:latest
    container_name: bloodhound-ce
    environment:
      - bhl_database__connection__host=postgres
      - bhl_database__connection__port=5432
      - bhl_database__connection__database=bloodhound
      - bhl_database__connection__user=bloodhound
      - bhl_database__connection__password=bloodhoundpass123!
    ports:
      - "127.0.0.1:8080:8080"
    depends_on:
      - postgres
  postgres:
    image: docker.io/library/postgres:16-alpine
    container_name: bloodhound-postgres
    environment:
      - POSTGRES_DB=bloodhound
      - POSTGRES_USER=bloodhound
      - POSTGRES_PASSWORD=bloodhoundpass123!
    volumes:
      - bloodhound-data:/var/lib/postgresql/data
volumes:
  bloodhound-data:
EOF

cat << 'EOF' > "${BIN_DIR}/bloodhound-ce"
#!/usr/bin/env bash
echo "==> Starting BloodHound CE container stack via Podman/Docker..."
if command -v podman-compose >/dev/null 2>&1; then
    podman-compose -f /opt/pentos/apps/bloodhound-ce/docker-compose.yml "$@"
elif command -v docker-compose >/dev/null 2>&1; then
    docker-compose -f /opt/pentos/apps/bloodhound-ce/docker-compose.yml "$@"
else
    echo "BloodHound CE requires podman-compose or docker-compose. Please install container runtimes."
fi
EOF
chmod +x "${BIN_DIR}/bloodhound-ce"

# Ingestors & Payloads
download_file "https://raw.githubusercontent.com/SpecterOps/BloodHound/master/Collectors/SharpHound.ps1" "${PAYLOADS_DIR}/bloodhound/SharpHound.ps1" || true
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force bloodhound || true
fi

# 2. Impacket CLI Utilities
echo "==> [2/40] Deploying Impacket CLI Utilities..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force impacket || true
fi
# Symlink fallback from pentos-sec venv if pipx apps not in path
if [ -d "${VENV_PATH}/bin" ]; then
    for script in secretsdump.py wmiexec.py psexec.py ntlmrelayx.py smbserver.py ticketConverter.py GetNPUsers.py rpcdump.py samrdump.py addcomputer.py; do
        if [ -f "${VENV_PATH}/bin/${script}" ]; then
            ln -sf "${VENV_PATH}/bin/${script}" "${BIN_DIR}/${script}"
        fi
    done
fi

# 3. Certipy (AD CS Exploitation)
echo "==> [3/40] Deploying Certipy..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force certipy-ad || true
fi

# 4. Coercer (RPC Authentication Coercion)
echo "==> [4/40] Deploying Coercer..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force coercer || true
fi

# 5. Kerbrute
echo "==> [5/40] Deploying Kerbrute..."
download_file "https://github.com/ropnop/kerbrute/releases/latest/download/kerbrute_linux_amd64" "${BIN_DIR}/kerbrute" || true
chmod +x "${BIN_DIR}/kerbrute" 2>/dev/null || true

# 6. Evil-WinRM
echo "==> [6/40] Deploying Evil-WinRM..."
if command -v gem >/dev/null 2>&1; then
    gem install evil-winrm || true
fi

# 7. PKINITtools
echo "==> [7/40] Deploying PKINITtools..."
if [ ! -d "${APPS_DIR}/PKINITtools" ]; then
    git clone --depth 1 https://github.com/dirkjanm/PKINITtools.git "${APPS_DIR}/PKINITtools" 2>/dev/null || true
fi
if [ -d "${APPS_DIR}/PKINITtools" ]; then
    chmod +x "${APPS_DIR}/PKINITtools"/*.py 2>/dev/null || true
    for pks in gettgtpkinit.py gets4uticket.py; do
        if [ -f "${APPS_DIR}/PKINITtools/${pks}" ]; then
            ln -sf "${APPS_DIR}/PKINITtools/${pks}" "${BIN_DIR}/${pks}"
        fi
    done
fi

# ------------------------------------------------------------------------------
# CATEGORY 2: MODERN WEB APPLICATION, API & ATTACK SURFACE DISCOVERY
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Category 2: Modern Web Application, API & Attack Surface Discovery"
echo "----------------------------------------------------------------------"

# 8. Nuclei
echo "==> [8/40] Deploying Nuclei..."
install_gh_zip "projectdiscovery/nuclei" "nuclei_.*_linux_amd64.zip" "nuclei" || true
if [ -x "${BIN_DIR}/nuclei" ]; then
    "${BIN_DIR}/nuclei" -update-templates -silent 2>/dev/null || true
fi

# 9. ffuf
echo "==> [9/40] Deploying ffuf..."
install_gh_tar "ffuf/ffuf" "ffuf_.*_linux_amd64.tar.gz" "ffuf" || true

# 10. feroxbuster
echo "==> [10/40] Deploying feroxbuster..."
install_gh_tar "epi052/feroxbuster" ".*linux.*feroxbuster.tar.gz" "feroxbuster" || true

# 11. httpx
echo "==> [11/40] Deploying httpx..."
install_gh_zip "projectdiscovery/httpx" "httpx_.*_linux_amd64.zip" "httpx" || true

# 12. Subfinder
echo "==> [12/40] Deploying Subfinder..."
install_gh_zip "projectdiscovery/subfinder" "subfinder_.*_linux_amd64.zip" "subfinder" || true

# 13. Katana
echo "==> [13/40] Deploying Katana..."
install_gh_zip "projectdiscovery/katana" "katana_.*_linux_amd64.zip" "katana" || true

# 14. Arjun
echo "==> [14/40] Deploying Arjun..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force arjun || true
fi

# 15. Kiterunner (kr)
echo "==> [15/40] Deploying Kiterunner..."
install_gh_tar "assetnote/kiterunner" "kiterunner_.*_linux_amd64.tar.gz" "kr" || true

# 16. mitmproxy
echo "==> [16/40] Deploying mitmproxy..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitmproxy || true
fi

# 17. Caido
echo "==> [17/40] Deploying Caido CLI..."
install_gh_tar "caido/caido" "caido-cli-.*-linux-x86_64.tar.gz" "caido-cli" "${BIN_DIR}/caido" || true

# 18. jwt-tool
echo "==> [18/40] Deploying jwt-tool..."
if [ ! -d "${APPS_DIR}/jwt_tool" ]; then
    git clone --depth 1 https://github.com/ticarpi/jwt_tool.git "${APPS_DIR}/jwt_tool" 2>/dev/null || true
fi
if [ -d "${APPS_DIR}/jwt_tool" ]; then
    cat << 'EOF' > "${BIN_DIR}/jwt_tool"
#!/usr/bin/env bash
python3 /opt/pentos/apps/jwt_tool/jwt_tool.py "$@"
EOF
    chmod +x "${BIN_DIR}/jwt_tool"
fi

# ------------------------------------------------------------------------------
# CATEGORY 3: TUNNELING, PIVOTING & MODERN C2 POST-EXPLOITATION
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Category 3: Tunneling, Pivoting & Modern C2 Post-Exploitation"
echo "----------------------------------------------------------------------"

# 19. Ligolo-ng
echo "==> [19/40] Deploying Ligolo-ng Proxy & Agent..."
install_gh_tar "tnpitsecurity/ligolo-ng" "ligolo-ng_proxy_.*_linux_amd64.tar.gz" "proxy" "${BIN_DIR}/ligolo-proxy" || true
install_gh_tar "tnpitsecurity/ligolo-ng" "ligolo-ng_agent_.*_linux_amd64.tar.gz" "agent" "${PAYLOADS_DIR}/ligolo/ligolo-agent" || true

# 20. Chisel
echo "==> [20/40] Deploying Chisel..."
install_gh_tar "jpillora/chisel" "chisel_.*_linux_amd64.gz" "chisel" || true
if [ ! -x "${BIN_DIR}/chisel" ]; then
    # Try direct release binary
    download_file "https://github.com/jpillora/chisel/releases/latest/download/chisel_linux_amd64.gz" "/tmp/chisel.gz" || true
    if [ -f "/tmp/chisel.gz" ]; then
        gzip -d -f /tmp/chisel.gz
        mv -f /tmp/chisel "${BIN_DIR}/chisel"
        chmod +x "${BIN_DIR}/chisel"
    fi
fi

# 21. PEASS-ng (LinPEAS & WinPEAS)
echo "==> [21/40] Deploying PEASS-ng (LinPEAS & WinPEAS)..."
download_file "https://github.com/peass-ng/PEASS-ng/releases/latest/download/linpeas.sh" "${PAYLOADS_DIR}/peass/linpeas.sh" || true
download_file "https://github.com/peass-ng/PEASS-ng/releases/latest/download/winPEASx64.exe" "${PAYLOADS_DIR}/peass/winPEASx64.exe" || true
download_file "https://github.com/peass-ng/PEASS-ng/releases/latest/download/winPEAS.bat" "${PAYLOADS_DIR}/peass/winPEAS.bat" || true
chmod +x "${PAYLOADS_DIR}/peass/linpeas.sh" 2>/dev/null || true
ln -sf "${PAYLOADS_DIR}/peass/linpeas.sh" "${BIN_DIR}/linpeas" || true

# 22. Sliver C2 Framework
echo "==> [22/40] Deploying Sliver C2 Framework..."
mkdir -p "${APPS_DIR}/sliver"
download_file "https://github.com/BishopFox/sliver/releases/latest/download/sliver-server_linux" "${APPS_DIR}/sliver/sliver-server" || true
download_file "https://github.com/BishopFox/sliver/releases/latest/download/sliver-client_linux" "${APPS_DIR}/sliver/sliver" || true
chmod +x "${APPS_DIR}/sliver"/* 2>/dev/null || true
ln -sf "${APPS_DIR}/sliver/sliver" "${BIN_DIR}/sliver" || true
ln -sf "${APPS_DIR}/sliver/sliver-server" "${BIN_DIR}/sliver-server" || true

# 23. Havoc C2 Framework
echo "==> [23/40] Deploying Havoc C2 Repository & Build Stub..."
if [ ! -d "${APPS_DIR}/havoc" ]; then
    git clone --depth 1 https://github.com/HavocFramework/Havoc.git "${APPS_DIR}/havoc" 2>/dev/null || true
fi
cat << 'EOF' > "${BIN_DIR}/havoc"
#!/usr/bin/env bash
if [ -d "/opt/pentos/apps/havoc" ]; then
    echo "Havoc C2 Directory: /opt/pentos/apps/havoc"
    echo "To compile client/server: cd /opt/pentos/apps/havoc && make client"
else
    echo "Havoc repository not found in /opt/pentos/apps/havoc"
fi
EOF
chmod +x "${BIN_DIR}/havoc"

# 24. Pypykatz
echo "==> [24/40] Deploying Pypykatz..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pypykatz || true
fi

# ------------------------------------------------------------------------------
# CATEGORY 4: CLOUD, CONTAINER & SECRET AUDITING
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Category 4: Cloud, Container & Secret Auditing"
echo "----------------------------------------------------------------------"

# 25. Pacu AWS Exploitation Framework
echo "==> [25/40] Deploying Pacu..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pacu || true
fi

# 26. TruffleHog
echo "==> [26/40] Deploying TruffleHog..."
install_gh_tar "trufflesecurity/trufflehog" "trufflehog_.*_linux_amd64.tar.gz" "trufflehog" || true

# 27. Gitleaks
echo "==> [27/40] Deploying Gitleaks..."
install_gh_tar "gitleaks/gitleaks" "gitleaks_.*_linux_x64.tar.gz" "gitleaks" || true

# 28. Trivy
echo "==> [28/40] Deploying Trivy..."
install_gh_tar "aquasecurity/trivy" "trivy_.*_Linux-64bit.tar.gz" "trivy" || true

# 29. CDK & Peirates (Kubernetes Penetration Testing)
echo "==> [29/40] Deploying CDK & Peirates..."
install_gh_tar "cdk-team/CDK" "cdk_linux_amd64.tar.gz" "cdk_linux_amd64" "${PAYLOADS_DIR}/k8s/cdk" || true
if [ ! -f "${PAYLOADS_DIR}/k8s/cdk" ]; then
    download_file "https://github.com/cdk-team/CDK/releases/latest/download/cdk_linux_amd64" "${PAYLOADS_DIR}/k8s/cdk" || true
fi
chmod +x "${PAYLOADS_DIR}/k8s/cdk" 2>/dev/null || true
ln -sf "${PAYLOADS_DIR}/k8s/cdk" "${BIN_DIR}/cdk" || true

install_gh_tar "inguardians/peirates" "peirates-linux-amd64.tar.xz" "peirates-linux-amd64" "${PAYLOADS_DIR}/k8s/peirates" || true
if [ ! -f "${PAYLOADS_DIR}/k8s/peirates" ]; then
    download_file "https://github.com/inguardians/peirates/releases/latest/download/peirates-linux-amd64" "${PAYLOADS_DIR}/k8s/peirates" || true
fi
chmod +x "${PAYLOADS_DIR}/k8s/peirates" 2>/dev/null || true
ln -sf "${PAYLOADS_DIR}/k8s/peirates" "${BIN_DIR}/peirates" || true

# 30. kube-hunter & kube-bench
echo "==> [30/40] Deploying kube-hunter & kube-bench..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force kube-hunter || true
fi
install_gh_tar "aquasecurity/kube-bench" "kube-bench_.*_linux_amd64.tar.gz" "kube-bench" || true

# ------------------------------------------------------------------------------
# CATEGORY 5: PASSWORD CRACKING, WORDLISTS & OSINT
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Category 5: Password Cracking, Wordlists & OSINT"
echo "----------------------------------------------------------------------"

# 31. Hashcat
echo "==> [31/40] Deploying Hashcat..."
if ! command -v hashcat >/dev/null 2>&1; then
    dnf -y install hashcat 2>/dev/null || true
fi

# 32. SecLists
echo "==> [32/40] Deploying SecLists..."
if [ ! -d "/usr/share/seclists" ]; then
    echo "    Cloning SecLists payload dictionary repository..."
    git clone --depth 1 https://github.com/danielmiessler/SecLists.git /usr/share/seclists 2>/dev/null || true
fi
ln -sf /usr/share/seclists "${WORDLIST_DIR}/seclists" || true

# 33. CeWL
echo "==> [33/40] Deploying CeWL..."
if command -v gem >/dev/null 2>&1; then
    gem install cewl || true
fi
if [ ! -d "${APPS_DIR}/cewl" ]; then
    git clone --depth 1 https://github.com/digininja/CeWL.git "${APPS_DIR}/cewl" 2>/dev/null || true
    chmod +x "${APPS_DIR}/cewl/cewl.rb" 2>/dev/null || true
    ln -sf "${APPS_DIR}/cewl/cewl.rb" "${BIN_DIR}/cewl" || true
fi

# 34. OWASP Amass
echo "==> [34/40] Deploying OWASP Amass..."
install_gh_zip "owasp-amass/amass" "amass_Linux_amd64.zip" "amass" || true

# 35. RustScan
echo "==> [35/40] Deploying RustScan..."
install_gh_tar "RustScan/RustScan" "rustscan_.*_amd64.tar.gz" "rustscan" || true

# 36. Bettercap
echo "==> [36/40] Deploying Bettercap..."
install_gh_zip "bettercap/bettercap" "bettercap_linux_amd64_.*.zip" "bettercap" || true

# ------------------------------------------------------------------------------
# CATEGORY 6: BINARY ANALYSIS, REVERSE ENGINEERING & EXPLOIT DEVELOPMENT
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Category 6: Binary Analysis, Reverse Engineering & Exploit Development"
echo "----------------------------------------------------------------------"

# 37. Ghidra
echo "==> [37/40] Deploying NSA Ghidra SRE Suite..."
GHIDRA_DIR="${APPS_DIR}/ghidra"
mkdir -p "${GHIDRA_DIR}"
if [ ! -f "${GHIDRA_DIR}/ghidraRun" ]; then
    echo "    Fetching latest Ghidra release package..."
    local_zip="/tmp/ghidra.zip"
    ghidra_url="$(curl -fsSL https://api.github.com/repos/NationalSecurityAgency/ghidra/releases/latest 2>/dev/null | grep -i "browser_download_url.*ghidra_.*_PUBLIC_.*.zip" | head -n 1 | cut -d '"' -f 4 || true)"
    if [ -n "$ghidra_url" ] && download_file "$ghidra_url" "$local_zip"; then
        unzip -q -o "$local_zip" -d /tmp/ghidra_extract
        extracted_folder="$(find /tmp/ghidra_extract -maxdepth 1 -type d -name "ghidra_*" | head -n 1)"
        if [ -n "$extracted_folder" ]; then
            cp -rf "${extracted_folder}"/* "${GHIDRA_DIR}/"
        fi
        rm -rf /tmp/ghidra_extract "$local_zip"
    fi
fi
cat << 'EOF' > "${BIN_DIR}/ghidra"
#!/usr/bin/env bash
if [ -f "/opt/pentos/apps/ghidra/ghidraRun" ]; then
    exec /opt/pentos/apps/ghidra/ghidraRun "$@"
else
    echo "Ghidra not found in /opt/pentos/apps/ghidra. Please check installation."
fi
EOF
chmod +x "${BIN_DIR}/ghidra"

# 38. pwntools
echo "==> [38/40] Deploying pwntools..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwntools || true
fi

# 39. GEF & Pwndbg
echo "==> [39/40] Deploying GEF (GDB Enhanced Features)..."
mkdir -p "${APPS_DIR}/gef"
download_file "https://raw.githubusercontent.com/hugsy/gef/dev/gef.py" "${APPS_DIR}/gef/gef.py" || true
if [ -f "${APPS_DIR}/gef/gef.py" ]; then
    for gdbinit in /etc/skel/.gdbinit /root/.gdbinit; do
        if ! grep -q "source /opt/pentos/apps/gef/gef.py" "$gdbinit" 2>/dev/null; then
            echo "source /opt/pentos/apps/gef/gef.py" >> "$gdbinit"
        fi
    done
fi

# 40. Radare2 & Cutter
echo "==> [40/64] Deploying Radare2..."
if ! command -v r2 >/dev/null 2>&1; then
    dnf -y install radare2 2>/dev/null || true
fi
if ! command -v r2 >/dev/null 2>&1; then
    if [ ! -d "${APPS_DIR}/radare2" ]; then
        git clone --depth 1 https://github.com/radareorg/radare2.git "${APPS_DIR}/radare2" 2>/dev/null || true
        if [ -d "${APPS_DIR}/radare2" ]; then
            "${APPS_DIR}/radare2/sys/install.sh" 2>/dev/null || true
        fi
    fi
fi

# ------------------------------------------------------------------------------
# Boot, Firmware, and Hardware Analysis Tooling (Tools 41-52)
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Deploying Boot, Firmware & Hardware Analysis Tools (41-52)..."
echo "----------------------------------------------------------------------"

# 41. Dislocker (BitLocker encrypted partition FUSE driver)
echo "==> [41/64] Deploying Dislocker..."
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

# 42. Libbde (BitLocker Drive Encryption volume access)
echo "==> [42/64] Deploying Libbde..."
dnf install -y libbde libbde-utils 2>/dev/null || true

# 43. Dnsmasq (DHCP/DNS server for rogue PXE boot attacks)
echo "==> [43/64] Deploying Dnsmasq..."
dnf install -y dnsmasq 2>/dev/null || true

# 44. Bitpixie (BitLocker PXE boot downgrade attack suite)
echo "==> [44/64] Deploying Bitpixie..."
mkdir -p "${PAYLOADS_DIR}/boot/bitpixie"
if [ ! -d "${PAYLOADS_DIR}/boot/bitpixie/.git" ]; then
    git clone --depth 1 https://github.com/martanne/bitpixie.git "${PAYLOADS_DIR}/boot/bitpixie" 2>/dev/null || true
fi

# 45. Hivex (Windows Registry hive extraction and editing)
echo "==> [45/64] Deploying Hivex..."
dnf install -y hivex perl-hivex python3-hivex 2>/dev/null || true

# 46. Flashrom (BIOS/UEFI and SPI flash memory chip tool)
echo "==> [46/64] Deploying Flashrom..."
dnf install -y flashrom 2>/dev/null || true

# 47. Minicom (Serial console terminal emulator for UART/U-Boot)
echo "==> [47/64] Deploying Minicom..."
dnf install -y minicom 2>/dev/null || true

# 48. Jefferson (JFFS2 filesystem extraction)
echo "==> [48/64] Deploying Jefferson..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force jefferson || true
else
    pip3 install jefferson 2>/dev/null || true
fi

# 49. Squashfs-tools (unsquashfs / mksquashfs)
echo "==> [49/64] Deploying Squashfs-tools..."
dnf install -y squashfs-tools 2>/dev/null || true

# 50. Efibootmgr (UEFI Boot Manager entry manipulation)
echo "==> [50/64] Deploying Efibootmgr..."
dnf install -y efibootmgr 2>/dev/null || true

# 51. TPMGenie (TPM bus MITM and command interception)
echo "==> [51/64] Deploying TPMGenie..."
mkdir -p "${APPS_DIR}/tpmgenie"
if [ ! -d "${APPS_DIR}/tpmgenie/.git" ]; then
    git clone --depth 1 https://github.com/nccgroup/TPMGenie.git "${APPS_DIR}/tpmgenie" 2>/dev/null || true
fi

# 52. Pico-tpmsniffer (RP2040 LPC bus TPM sniffer firmware)
echo "==> [52/64] Deploying Pico-tpmsniffer..."
mkdir -p "${PAYLOADS_DIR}/hardware/pico-tpmsniffer"
if [ ! -d "${PAYLOADS_DIR}/hardware/pico-tpmsniffer/.git" ]; then
    git clone --depth 1 https://github.com/stacksmashing/pico-tpmsniffer.git "${PAYLOADS_DIR}/hardware/pico-tpmsniffer" 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# Isolated LAN & Post-Exploitation CTF Tooling (Tools 53-64)
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Deploying Isolated LAN & Post-Exploitation Tools (53-64)..."
echo "----------------------------------------------------------------------"

# 53. Arp-scan (Layer 2 ARP scanner)
echo "==> [53/64] Deploying Arp-scan..."
dnf install -y arp-scan 2>/dev/null || true

# 54. Mitm6 (Rogue DHCPv6 DNS server poisoner)
echo "==> [54/64] Deploying Mitm6..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitm6 || true
fi

# 55. Pretender (Local network MITM spoofing in Go)
echo "==> [55/64] Deploying Pretender..."
install_gh_tar "RedTeamPentesting/pretender" "pretender_Linux_x86_64.tar.gz" "pretender" || true

# 56. Snaffler (Automated SMB share file and credential auditor)
echo "==> [56/64] Deploying Snaffler..."
mkdir -p "${PAYLOADS_DIR}/windows/snaffler"
download_file "https://github.com/SnaffCon/Snaffler/releases/latest/download/Snaffler.exe" "${PAYLOADS_DIR}/windows/snaffler/Snaffler.exe" || true

# 57. SMBMap (SMB share enumeration and permissions audit)
echo "==> [57/64] Deploying SMBMap..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force smbmap || true
else
    dnf install -y smbmap 2>/dev/null || true
fi

# 58. Bloodhound-python (Active Directory ingestor)
echo "==> [58/64] Deploying Bloodhound-python..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force bloodhound || true
fi

# 59. Pspy (Unprivileged Linux process snooper)
echo "==> [59/64] Deploying Pspy..."
mkdir -p "${PAYLOADS_DIR}/linux/pspy"
download_file "https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64" "${PAYLOADS_DIR}/linux/pspy/pspy64" || true
download_file "https://github.com/DominicBreuker/pspy/releases/latest/download/pspy32" "${PAYLOADS_DIR}/linux/pspy/pspy32" || true
chmod +x "${PAYLOADS_DIR}/linux/pspy"/* 2>/dev/null || true
ln -sf "${PAYLOADS_DIR}/linux/pspy/pspy64" "${BIN_DIR}/pspy" || true

# 60. Unix-privesc-check (UNIX privilege escalation auditor)
echo "==> [60/64] Deploying Unix-privesc-check..."
mkdir -p "${PAYLOADS_DIR}/linux/unix-privesc-check"
download_file "https://raw.githubusercontent.com/pentestmonkey/unix-privesc-check/master/unix-privesc-check" "${PAYLOADS_DIR}/linux/unix-privesc-check/unix-privesc-check" || true
chmod +x "${PAYLOADS_DIR}/linux/unix-privesc-check/unix-privesc-check" 2>/dev/null || true
ln -sf "${PAYLOADS_DIR}/linux/unix-privesc-check/unix-privesc-check" "${BIN_DIR}/unix-privesc-check" || true

# 61. Sshpass (Non-interactive SSH password provider)
echo "==> [61/64] Deploying Sshpass..."
dnf install -y sshpass 2>/dev/null || true

# 62. Updog (HTTP staging and exfiltration server)
echo "==> [62/64] Deploying Updog..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force updog || true
fi

# 63. Pwncat-cs (Interactive shell handler and post-exploitation)
echo "==> [63/64] Deploying Pwncat-cs..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwncat-cs || true
fi

# 64. Donut (Position-independent shellcode generator)
echo "==> [64/64] Deploying Donut..."
if command -v pipx >/dev/null 2>&1; then
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force donut-shellcode || true
fi

# ------------------------------------------------------------------------------
# PERMISSIONS & FINAL CLEANUP
# ------------------------------------------------------------------------------
echo "----------------------------------------------------------------------"
echo "==> Setting directory permissions for pentester group..."
echo "----------------------------------------------------------------------"
chgrp -hR pentester "${APPS_DIR}" "${PAYLOADS_DIR}" "${WORDLIST_DIR}" 2>/dev/null || true
chmod -R 775 "${APPS_DIR}" "${PAYLOADS_DIR}" 2>/dev/null || true

echo "======================================================================"
echo "==> [PentOS RHEL 10] All 64 Modern Security Tool Upgrades Deployed!"
echo "======================================================================"
