#!/usr/bin/env bash
# ==============================================================================
# infra/rhel/scripts/build-gold-pipeline-rhel.sh
# PentOS RHEL 10 Golden Image Automated Zero-Approval Pipeline
#
# Executes end-to-end automated pipeline without manual intervention:
# 1. Validates host prerequisites and Packer template
# 2. Bakes base RHEL 10 QCOW2 with Kickstart (pentos-centos10-base.qcow2)
# 3. Tests ephemeral VM with Terraform + Libvirt
# 4. Runs in-guest verification (guest-verify.sh)
# 5. Executes SSG SCAP lockdown and audit, harvesting reports to audit/centos10/
# 6. Generalizes, compresses, checksums, and manifests pentos-centos10-<VERSION>.qcow2
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"

echo "======================================================================"
echo "==> [PentOS RHEL 10] Initiating Zero-Approval Golden Pipeline..."
echo "======================================================================"

# Step 1: Run end-to-end verification harness
echo "==> [Step 1/2] Executing VM lifecycle verification..."
"${SCRIPT_DIR}/verify-build.sh" "$@"

# Step 2: Apply cs10-stig lockdowns, audit, and archive golden master
echo "==> [Step 2/2] Applying cs10-stig lockdowns, auditing, and archiving golden master..."
"${SCRIPT_DIR}/run-scap-audit-rhel.sh" --archive-gold

echo "======================================================================"
echo "==> [PentOS RHEL 10] Golden Image Pipeline Completed Successfully!"
echo "======================================================================"
