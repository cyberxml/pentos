#!/usr/bin/env bash
# ==============================================================================
# entrypoint-ubuntu.sh
# PentOS Ubuntu 24.04 LTS Container Entrypoint Script
# Mirrors the PentOS Ubuntu 24.04 Desktop Golden Master runtime environment
# ==============================================================================

set -e

# Source PentOS profile environments if running interactively
if [ -f /etc/profile.d/pentos-python.sh ]; then
    . /etc/profile.d/pentos-python.sh
fi

if [ -f /etc/profile.d/pentos-metasploit.sh ]; then
    . /etc/profile.d/pentos-metasploit.sh
fi

# Ensure standard PATH and terminal defaults
export PATH="/opt/pentos/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH}"
export TERM="${TERM:-xterm}"

# If running as root but USER is requested as penne, or execute arbitrary args
if [ "$#" -eq 0 ]; then
    exec /bin/bash
else
    exec "$@"
fi
