#!/usr/bin/env bash
# ==============================================================================
# pentos-build-metasploit.sh
# PentOS RHEL 10 Metasploit Framework & PostgreSQL 16 Deployment
#
# Changes for RHEL 10:
# - Replaced legacy HTTP RPM scraping with Rapid7 modern omnibus installer
# - Configured PostgreSQL 16 database backend and msfdb initialization
# - Configured group permissions and PATH profile integration
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Deploying Metasploit Framework..."

mkdir -p /opt/pentos/apps
cd /opt/pentos/apps

# 1. Install PostgreSQL 16 Database Backend
echo "==> Ensuring PostgreSQL Server is installed and configured..."
dnf -y install postgresql-server postgresql-contrib

if [ ! -f /var/lib/pgsql/data/PG_VERSION ]; then
    echo "==> Initializing PostgreSQL database cluster..."
    postgresql-setup --initdb || true
fi

echo "==> Enabling and starting PostgreSQL service..."
systemctl enable --now postgresql

# 2. Deploy Rapid7 Metasploit Framework via Omnibus
echo "==> Fetching and running Rapid7 Metasploit omnibus installer..."
MSF_INSTALL_SCRIPT="/tmp/msfinstall"
curl -fsSL https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb -o "${MSF_INSTALL_SCRIPT}"
chmod 755 "${MSF_INSTALL_SCRIPT}"
"${MSF_INSTALL_SCRIPT}"
rm -f "${MSF_INSTALL_SCRIPT}"

# 3. Configure Metasploit Database
echo "==> Initializing Metasploit database..."
if command -v msfdb >/dev/null 2>&1; then
    # Run msfdb init as penne if available, otherwise root
    if id -u penne >/dev/null 2>&1; then
        su - penne -c "msfdb init" || true
    else
        msfdb init || true
    fi
fi

# 4. Group Permissions & Environment Paths
echo "==> Configuring group permissions for pentester..."
if [ -d /opt/metasploit-framework ]; then
    chgrp -hR pentester /opt/metasploit-framework || true
    chmod -R 775 /opt/metasploit-framework/bin || true
fi

cat << 'EOF' > /etc/profile.d/pentos-metasploit.sh
# PentOS Metasploit Path Configuration
if [ -d /opt/metasploit-framework/bin ]; then
    export PATH="${PATH}:/opt/metasploit-framework/bin"
fi
EOF
chmod 0644 /etc/profile.d/pentos-metasploit.sh

echo "==> [PentOS RHEL 10] Metasploit Framework deployment complete."
