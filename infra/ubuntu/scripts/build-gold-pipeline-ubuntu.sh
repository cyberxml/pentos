#!/usr/bin/env bash
# ==============================================================================
# infra/ubuntu/scripts/build-gold-pipeline-ubuntu.sh
# PentOS Ubuntu 24.04 LTS Golden Image Automated Zero-Approval Pipeline
#
# Executes end-to-end automated pipeline without manual intervention:
# 1. Validates host prerequisites and Packer template
# 2. Bakes base Ubuntu 24.04 QCOW2 with Subiquity autoinstall
# 3. Tests ephemeral VM with Terraform + Libvirt
# 4. Runs in-guest verification (guest-verify-ubuntu.sh)
# 5. Generalizes, compresses, checksums, and manifests pentos-ubuntu2404-<VERSION>.qcow2
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"

echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Initiating Zero-Approval Golden Pipeline..."
echo "======================================================================"

# Step 1: Run end-to-end verification harness
echo "==> [Step 1/2] Executing VM lifecycle verification..."
"${SCRIPT_DIR}/verify-build-ubuntu.sh" "$@"

# Step 2: Apply DISA STIG lockdowns, audit, and archive golden master
echo "==> [Step 2/2] Applying DISA STIG lockdowns, auditing, and archiving golden master..."
"${SCRIPT_DIR}/run-scap-audit-ubuntu.sh" --archive-gold

echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Golden Image Pipeline Completed Successfully!"
echo "======================================================================"
