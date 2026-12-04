#!/usr/bin/env bash
# ==============================================================================
# pentos-build-5-pip.sh
# PentOS RHEL 10 Python 3 & Pipx Security Tooling Deployment
#
# Changes for RHEL 10:
# - Completely removed Python 2.7 site-packages monkeypatches and requirements hacks
# - Enforced PEP 668 compliance by utilizing isolated virtual environments and pipx
# - Created shared security tool virtual environment at /opt/pentos/venvs/pentos-sec
# - Installed standalone penetration testing CLI tools via system pipx
# - Replaced dead/deprecated packages (BeautifulSoup 3 -> bs4, crackmapexec -> netexec,
#   awsscout2 -> scoutsuite, harvester -> theHarvester)
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Modernizing Python 3 & Pip Environment (PEP 668 Compliant)..."

PENTOS_VENV_DIR="/opt/pentos/venvs"
PENTOS_BIN_DIR="/opt/pentos/bin"
mkdir -p "${PENTOS_VENV_DIR}" "${PENTOS_BIN_DIR}"
chgrp -R pentester /opt/pentos || true
chmod 775 /opt/pentos/bin /opt/pentos/venvs || true

# 1. Ensure Pipx is available for standalone CLI tools
echo "==> Configuring Pipx isolated application environment..."
export PIPX_HOME="/opt/pentos/pipx"
export PIPX_BIN_DIR="/usr/local/bin"

if command -v pipx >/dev/null 2>&1; then
    echo "==> Installing standalone security utilities via pipx..."
    # NetExec (Actively maintained fork of CrackMapExec)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force git+https://github.com/Pennyw0rth/NetExec || true
    # Reconnaissance & Cloud Auditing
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force theHarvester || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force scoutsuite || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force sslyze || true

    # 40-Tool Upgrades: Active Directory, Identity & Post-Exploitation
    echo "==> [UPGRADES] Installing Active Directory, Web & Cloud tools via pipx..."
    # Tool 2: Impacket CLI Utilities (secretsdump.py, wmiexec.py, psexec.py, ntlmrelayx.py, etc.)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force impacket || true
    # Tool 3: Certipy (AD CS exploitation)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force certipy-ad || true
    # Tool 4: Coercer (RPC authentication coercion)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force coercer || true
    # Tool 1: BloodHound Python Ingestor
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force bloodhound || true
    # Tool 14: Arjun (HTTP parameter discovery)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force arjun || true
    # Tool 16: mitmproxy (Interactive HTTPS interception)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitmproxy || true
    # Tool 24: Pypykatz (Offline Mimikatz parser)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pypykatz || true
    # Tool 25: Pacu (AWS exploitation framework)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pacu || true
    # Tool 30: kube-hunter (Kubernetes vulnerability hunter)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force kube-hunter || true
    # Tool 38: pwntools (CTF and exploit development)
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwntools || true

    # Isolated LAN, Active Directory & Hardware Tools via Pipx
    echo "==> Installing additional isolated LAN, hardware & post-exploitation utilities via pipx..."
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force mitm6 || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force smbmap || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force updog || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force pwncat-cs || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force donut-shellcode || true
    PIPX_HOME="${PIPX_HOME}" PIPX_BIN_DIR="${PIPX_BIN_DIR}" pipx install --force jefferson || true
fi

# 2. Setup Dedicated PentOS Python 3 Virtual Environment
VENV_PATH="${PENTOS_VENV_DIR}/pentos-sec"
echo "==> Creating core security virtual environment at ${VENV_PATH}..."
if [ ! -d "${VENV_PATH}" ]; then
    python3 -m venv "${VENV_PATH}"
fi

echo "==> Upgrading core venv packaging toolchain..."
"${VENV_PATH}/bin/pip" install --upgrade pip setuptools wheel

echo "==> Installing modernized security libraries into pentos-sec venv..."
"${VENV_PATH}/bin/pip" install \
    incremental \
    passlib \
    olefile \
    beautifulsoup4 \
    scrapy \
    impacket \
    cryptography \
    autopwn \
    trueseeing \
    pwntools \
    pypykatz \
    certipy-ad \
    mitm6 \
    smbmap \
    updog \
    pwncat-cs \
    donut-shellcode \
    jefferson \
    jwt || true

# Expose virtual environment wrapper scripts
cat << 'EOF' > /etc/profile.d/pentos-python.sh
# PentOS Python & Tooling Environment Path
export PATH="/opt/pentos/bin:/usr/local/bin:${PATH}"
alias pentos-py="/opt/pentos/venvs/pentos-sec/bin/python3"
alias pentos-pip="/opt/pentos/venvs/pentos-sec/bin/pip"
EOF
chmod 0644 /etc/profile.d/pentos-python.sh

# 3. Node.js Utilities
echo "==> Installing Node.js security utilities..."
if command -v npm >/dev/null 2>&1; then
    npm install -g ssh2 || true
fi

echo "==> [PentOS RHEL 10] Python 3 tooling deployment complete."
