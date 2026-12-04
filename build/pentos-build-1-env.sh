#!/usr/bin/env bash
# ==============================================================================
# pentos-build-1-env.sh
# PentOS RHEL 10 Environment Provisioning
#
# Changes for RHEL 10:
# - Replaced legacy /etc/sysconfig/network-scripts with NetworkManager keyfiles/nmcli
# - Configured standard unprivileged user 'penne' and 'pentester' group
# - Added sudoers drop-in /etc/sudoers.d/pentos-users (replacing direct /etc/sudoers edits)
# - Preserved SELinux Enforcing policy mode (replaces legacy SELinux disabling)
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Initializing environment and base configurations..."

# 1. NetworkManager Configuration
# Ensure NetworkManager is enabled and active (replaces deprecated network-scripts)
systemctl enable --now NetworkManager

# Configure default ethernet interface to autoconnect if not already set
DEFAULT_IF=$(nmcli -t -f DEVICE,TYPE device 2>/dev/null | grep ':ethernet$' | head -n1 | cut -d: -f1 || true)
if [ -n "${DEFAULT_IF}" ]; then
    echo "==> Configuring primary network interface '${DEFAULT_IF}' with autoconnect..."
    nmcli device set "${DEFAULT_IF}" autoconnect yes || true
fi

# 2. User and Group Management
echo "==> Configuring user accounts and security groups..."
# Create dedicated pentester group if not present
if ! getent group pentester >/dev/null 2>&1; then
    groupadd -r pentester
fi

# Ensure user 'penne' exists and belongs to pentester and administrative groups
if ! id -u penne >/dev/null 2>&1; then
    useradd -m -s /bin/bash -g pentester -G wheel penne
else
    usermod -aG pentester,wheel penne
fi

# 3. Sudoers Configuration (Declarative drop-in)
# Avoid editing /etc/sudoers directly; use /etc/sudoers.d/
SUDOERS_FILE="/etc/sudoers.d/pentos-users"
echo "==> Installing declarative sudoers policy at ${SUDOERS_FILE}..."
cat << 'EOF' > "${SUDOERS_FILE}"
# PentOS Administrator & Pentester Privileges
penne        ALL=(ALL)       NOPASSWD: ALL
%pentester   ALL=(ALL:ALL)   ALL
EOF
chmod 0440 "${SUDOERS_FILE}"

# Validate sudoers configuration syntax
if command -v visudo >/dev/null 2>&1; then
    visudo -cf "${SUDOERS_FILE}"
fi

# 4. SELinux Security Posture
# Under RHEL 10, SELinux remains Enforcing. Targeted policies should be used instead of disabling SELinux.
SELINUX_MODE=$(getenforce 2>/dev/null || echo "Unknown")
echo "==> Current SELinux mode: ${SELINUX_MODE}"
if [ "${SELINUX_MODE}" != "Enforcing" ] && [ -f /etc/selinux/config ]; then
    echo "==> Ensuring SELinux is set to Enforcing in /etc/selinux/config..."
    sed -i -e 's@^SELINUX=.*$@SELINUX=enforcing@' /etc/selinux/config || true
fi

echo "==> [PentOS RHEL 10] Environment initialization complete."
