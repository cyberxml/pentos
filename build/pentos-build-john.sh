#!/usr/bin/env bash
# ==============================================================================
# pentos-build-john.sh
# PentOS RHEL 10 John the Ripper (Bleeding-Jumbo) Build & Deployment
#
# Changes for RHEL 10:
# - Replaced legacy John 1.8.0 core with John the Ripper Bleeding-Jumbo
# - Built natively against system OpenSSL 3.x with OpenMP multi-threading
# - Automated symlink registration and wordlist staging
# ==============================================================================

set -euo pipefail

echo "==> [PentOS RHEL 10] Building John the Ripper (Bleeding-Jumbo)..."

# 1. Install Build Prerequisites
dnf -y --setopt=strict=0 install \
    gcc \
    gcc-c++ \
    make \
    git \
    openssl-devel \
    yasm \
    gmp-devel \
    libpcap-devel \
    bzip2-devel \
    zlib-devel

APPS_DIR="/opt/pentos/apps"
mkdir -p "${APPS_DIR}"
cd "${APPS_DIR}"

# 2. Fetch John Bleeding-Jumbo
JOHN_DIR="${APPS_DIR}/john"
if [ ! -d "${JOHN_DIR}" ]; then
    echo "==> Cloning John the Ripper bleeding-jumbo branch..."
    git clone --depth 1 https://github.com/openwall/john -b bleeding-jumbo "${JOHN_DIR}"
else
    echo "==> Updating existing John source tree..."
    cd "${JOHN_DIR}"
    git pull || true
fi

# 3. Compile against OpenSSL 3.x with OpenMP Support
cd "${JOHN_DIR}/src"
echo "==> Configuring John the Ripper for OpenSSL 3.x and OpenMP..."
./configure --enable-openmp CFLAGS="-O3 -Wall -Wno-deprecated-declarations"

echo "==> Compiling John the Ripper binaries..."
make -s clean
make -sj"$(nproc)"

# 4. Binary Registration and Permissions
echo "==> Registering john wrapper and runtime files to /usr/local/bin..."
rm -f /usr/local/bin/john
cat << 'EOF' > /usr/local/bin/john
#!/usr/bin/env bash
exec /opt/pentos/apps/john/run/john "$@"
EOF
chmod 755 /usr/local/bin/john
ln -sf "${JOHN_DIR}/run/john.conf" /usr/local/bin/john.conf
ln -sf "${JOHN_DIR}/run/password.lst" /usr/local/bin/password.lst
for f in "${JOHN_DIR}/run"/*.conf "${JOHN_DIR}/run"/*.chr "${JOHN_DIR}/run"/*.lst; do
    if [ -f "$f" ]; then
        ln -sf "$f" "/usr/local/bin/$(basename "$f")"
    fi
done

# Stage openwall password dictionary if not present
if [ ! -f "${JOHN_DIR}/run/openwall.dico" ]; then
    echo "==> Downloading default Openwall password dictionary..."
    curl -fsSL http://mirrors.kernel.org/openwall/wordlists/all.gz | gunzip -c > "${JOHN_DIR}/run/openwall.dico" || true
fi

chgrp -hR pentester "${JOHN_DIR}" || true
chmod 750 "${JOHN_DIR}" || true
chmod 770 "${JOHN_DIR}/run" || true

echo "==> [PentOS RHEL 10] John the Ripper compilation and installation complete."
