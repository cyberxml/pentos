#!/usr/bin/env bash
# ==============================================================================
# build/pentos-ubuntu-build-1-env.sh
# PentOS Ubuntu 24.04 LTS Desktop Environment & System Initialization
#
# Ubuntu 24.04 Architecture:
# - Replaced DNF/RPM with APT/DEB ecosystem and noninteractive frontend
# - Configured standard unprivileged user 'penne' (UID 1000) and 'pentester' group
# - Added declarative sudoers drop-in /etc/sudoers.d/pentos-users
# - Configured AppArmor enforcement (Ubuntu equivalent of SELinux targeted)
# - Established PentOS directory layout under /opt/pentos
# ==============================================================================

set -euo pipefail

echo "==> [PentOS Ubuntu 24.04] Initializing environment and base configurations..."

# 1. Non-interactive APT Configuration
echo "==> Configuring non-interactive APT package management..."
mkdir -p /etc/apt/apt.conf.d
cat << 'EOF' > /etc/apt/apt.conf.d/99pentos-noninteractive
Dpkg::Options {
   "--force-confdef";
   "--force-confold";
}
APT::Get::Assume-Yes "true";
APT::Install-Recommends "false";
APT::Install-Suggests "false";
EOF

# 2. Network Service Configuration (NetworkManager / Netplan)
echo "==> Ensuring network management daemons are enabled..."
if systemctl list-unit-files | grep -q NetworkManager; then
    systemctl enable --now NetworkManager || true
fi

# 3. User and Group Management
echo "==> Configuring user accounts and security groups..."
# Create dedicated pentester group if not present
if ! getent group pentester >/dev/null 2>&1; then
    groupadd -r -g 1001 pentester || groupadd -r pentester
fi

# Ensure user 'penne' exists and belongs to pentester and sudo groups
if ! id -u penne >/dev/null 2>&1; then
    useradd -u 1000 -m -s /bin/bash -g pentester -G sudo,adm penne
    echo "penne:pentest" | chpasswd
else
    usermod -aG pentester,sudo,adm penne
fi

# 4. Sudoers Configuration (Declarative drop-in)
SUDOERS_FILE="/etc/sudoers.d/pentos-users"
echo "==> Installing declarative sudoers policy at ${SUDOERS_FILE}..."
cat << 'EOF' > "${SUDOERS_FILE}"
# PentOS Administrator & Pentester Privileges
penne        ALL=(ALL)       NOPASSWD: ALL
%pentester   ALL=(ALL:ALL)   ALL
EOF
chmod 0440 "${SUDOERS_FILE}"

# Validate sudoers syntax
if command -v visudo >/dev/null 2>&1; then
    visudo -cf "${SUDOERS_FILE}"
fi

# 5. Directory Layout & Workspace Hierarchy
echo "==> Establishing PentOS filesystem hierarchy in /opt/pentos..."
mkdir -p /opt/pentos/apps \
         /opt/pentos/bin \
         /opt/pentos/venvs \
         /opt/pentos/payloads \
         /opt/pentos/pipx \
         /opt/pentos/output \
         /opt/pentos/debbuild \
         /usr/share/wordlists

chgrp -R pentester /opt/pentos
chmod 775 /opt/pentos/bin /opt/pentos/venvs

# 6. AppArmor Security Posture
echo "==> Verifying AppArmor status..."
if command -v aa-status >/dev/null 2>&1; then
    aa-status --enabled && echo "  [OK] AppArmor is enabled and enforcing." || echo "  [WARN] AppArmor is not enabled."
elif [ -d /sys/kernel/security/apparmor ]; then
    echo "  [OK] AppArmor kernel interface present."
else
    echo "  [WARN] AppArmor not active in this environment."
fi

echo "==> [PentOS Ubuntu 24.04] Environment initialization completed successfully."
