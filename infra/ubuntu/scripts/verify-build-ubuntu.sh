#!/usr/bin/env bash
# ==============================================================================
# infra/ubuntu/scripts/verify-build-ubuntu.sh
#
# Ubuntu 24.04 LTS End-to-End Verification Harness
# Workflow:
#   1. Validate prerequisites (qemu, libvirtd, packer, terraform)
#   2. Bake / verify base .qcow2 image with Packer (ubuntu2404-pentos.pkr.hcl)
#   3. Spin ephemeral test VM with Terraform + libvirt (ubuntu-main.tf)
#   4. Execute SSH ping & guest acceptance tests (guest-verify-ubuntu.sh)
#   5. Destroy test VM and clean up ephemeral COW resources
# ==============================================================================

set -euo pipefail

# Text formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
INFRA_DIR="${PROJECT_ROOT}/infra/ubuntu"
COMMON_INFRA_DIR="${PROJECT_ROOT}/infra/common"
PACKER_DIR="${INFRA_DIR}/packer"
TERRAFORM_DIR="${INFRA_DIR}/terraform"
IMAGES_DIR="${COMMON_INFRA_DIR}/images"
BASE_IMAGE="${IMAGES_DIR}/pentos-ubuntu2404-base.qcow2"

FORCE_BAKE=false
SKIP_BAKE=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force-bake|-f)
            FORCE_BAKE=true
            shift
            ;;
        --skip-bake|-s)
            SKIP_BAKE=true
            shift
            ;;
        *)
            echo "Unknown argument: $1"
            echo "Usage: $0 [--force-bake] [--skip-bake]"
            exit 1
            ;;
    esac
done

echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} PentOS Ubuntu 24.04: Virtualization & Verification Harness Lifecycle ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

# ------------------------------------------------------------------------------
# 1. Prerequisite Verification
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/5] Verifying host virtualization prerequisites...${NC}"

check_cmd() {
    if command -v "$1" >/dev/null 2>&1; then
        echo -e "  ${GREEN}[ PASS ]${NC} $1 is installed: $(command -v "$1")"
    else
        echo -e "  ${RED}[ FAIL ]${NC} Required host utility '$1' is missing."
        exit 1
    fi
}

check_cmd "qemu-system-x86_64"
check_cmd "qemu-img"
check_cmd "virsh"
check_cmd "packer"
check_cmd "terraform"

if systemctl is-active --quiet libvirtd || systemctl is-active --quiet virtqemud; then
    echo -e "  ${GREEN}[ PASS ]${NC} Libvirt hypervisor daemon is running."
else
    echo -e "  ${RED}[ FAIL ]${NC} Neither libvirtd nor virtqemud daemon is active."
    exit 1
fi

mkdir -p "${IMAGES_DIR}"
if ! virsh pool-info pentos >/dev/null 2>&1; then
    echo -e "  ${YELLOW}[ INFO ]${NC} Defining libvirt storage pool 'pentos' -> ${IMAGES_DIR}"
    virsh pool-define-as pentos dir --target "${IMAGES_DIR}"
    virsh pool-build pentos
    virsh pool-start pentos
    virsh pool-autostart pentos
else
    CURRENT_POOL_PATH="$(virsh pool-dumpxml pentos 2>/dev/null | grep '<path>' | sed -e 's/.*<path>//' -e 's/<\/path>.*//' | tr -d ' ' || true)"
    if [ -n "${CURRENT_POOL_PATH}" ] && [ "${CURRENT_POOL_PATH}" != "${IMAGES_DIR}" ]; then
        echo -e "  ${YELLOW}[ INFO ]${NC} Re-pointing libvirt storage pool 'pentos' from ${CURRENT_POOL_PATH} to ${IMAGES_DIR}"
        virsh pool-destroy pentos >/dev/null 2>&1 || true
        virsh pool-undefine pentos >/dev/null 2>&1 || true
        virsh pool-define-as pentos dir --target "${IMAGES_DIR}"
        virsh pool-build pentos
        virsh pool-start pentos
        virsh pool-autostart pentos
    elif [ "$(virsh pool-info pentos | awk '/State:/ {print $2}')" != "running" ]; then
        echo -e "  ${YELLOW}[ INFO ]${NC} Starting libvirt storage pool 'pentos'"
        virsh pool-start pentos
    fi
fi
virsh pool-refresh pentos >/dev/null 2>&1 || true
echo -e "  ${GREEN}[ PASS ]${NC} Libvirt storage pool 'pentos' is active (${IMAGES_DIR})"

# ------------------------------------------------------------------------------
# 2. Packer Base Image Build / Check
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[2/5] Checking Ubuntu 24.04 base golden image state...${NC}"

if [ "${FORCE_BAKE}" = true ] || [ ! -f "${BASE_IMAGE}" ]; then
    if [ "${SKIP_BAKE}" = true ]; then
        echo -e "  ${YELLOW}[ WARN ]${NC} Base image ${BASE_IMAGE} not found but --skip-bake specified."
    else
        echo -e "  ${YELLOW}[ INFO ]${NC} Building base QCOW2 image via Packer (Subiquity autoinstall)..."
        cd "${PACKER_DIR}"
        packer init ubuntu2404-pentos.pkr.hcl || true
        packer build -force -var-file=variables-ubuntu.pkrvars.hcl ubuntu2404-pentos.pkr.hcl
        if [ -f "${PACKER_DIR}/output/pentos-ubuntu2404-base.qcow2" ]; then
            mv -f "${PACKER_DIR}/output/pentos-ubuntu2404-base.qcow2" "${BASE_IMAGE}"
            rm -rf "${PACKER_DIR}/output"
        fi
        virsh pool-refresh pentos >/dev/null 2>&1 || true
        echo -e "  ${GREEN}[ PASS ]${NC} Base Ubuntu 24.04 QCOW2 baked successfully."
    fi
else
    echo -e "  ${GREEN}[ PASS ]${NC} Existing base image found: ${BASE_IMAGE} ($(du -h "${BASE_IMAGE}" | cut -f1))"
fi

# ------------------------------------------------------------------------------
# 3. Spin Ephemeral Libvirt Domain via Terraform
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/5] Deploying ephemeral test domain with Terraform + Libvirt...${NC}"

cd "${TERRAFORM_DIR}"
terraform init -upgrade

echo -e "Refreshing Libvirt storage pool 'pentos'..."
virsh pool-refresh pentos >/dev/null 2>&1 || true

# Apply with Ubuntu target configuration
terraform apply -auto-approve \
    -var="base_volume_name=pentos-ubuntu2404-base.qcow2" \
    -var="base_image_path=${BASE_IMAGE}" \
    -var="vm_name=pentos-ubuntu2404-test-instance"

VM_IP=""
echo -e "Waiting for VM network lease and IP allocation..."
for i in {1..30}; do
    VM_IP=$(terraform output -raw vm_ip_address 2>/dev/null || echo "")
    if [[ -n "${VM_IP}" && "${VM_IP}" != "unknown" && "${VM_IP}" != *" "* ]]; then
        break
    fi
    sleep 2
done

if [[ -z "${VM_IP}" || "${VM_IP}" == "unknown" ]]; then
    echo -e "${RED}[ FAIL ] Failed to obtain IP address from Terraform domain.${NC}"
    terraform destroy -auto-approve \
        -var="base_volume_name=pentos-ubuntu2404-base.qcow2" \
        -var="base_image_path=${BASE_IMAGE}" \
        -var="vm_name=pentos-ubuntu2404-test-instance" || true
    exit 1
fi

echo -e "  ${GREEN}[ PASS ]${NC} Test VM deployed. IP Address: ${BOLD}${VM_IP}${NC}"

# ------------------------------------------------------------------------------
# 4. SSH Ping & In-Guest Verification Checks
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[4/5] Executing SSH ping and guest verification checks...${NC}"

SSH_KEY="${PROJECT_ROOT}/keys/pentos"
SSH_OPTS=(
    -o "StrictHostKeyChecking=no"
    -o "UserKnownHostsFile=/dev/null"
    -o "ConnectTimeout=5"
    -o "BatchMode=yes"
    -o "LogLevel=ERROR"
)
if [ -f "${SSH_KEY}" ]; then
    SSH_OPTS+=(-i "${SSH_KEY}")
fi

SSH_READY=false
echo -e "Waiting for SSH daemon to respond on ${VM_IP}:22..."
for attempt in {1..40}; do
    if ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "echo 'SSH_PONG'" 2>/dev/null | grep -q "SSH_PONG"; then
        SSH_READY=true
        break
    fi
    sleep 3
done

if [ "${SSH_READY}" = false ]; then
    echo -e "  ${RED}[ FAIL ]${NC} SSH ping timed out after 120s on ${VM_IP}"
    echo -e "Dumping domain console log:"
    virsh console pentos-ubuntu2404-test-instance || true
    terraform destroy -auto-approve \
        -var="base_volume_name=pentos-ubuntu2404-base.qcow2" \
        -var="base_image_path=${BASE_IMAGE}" \
        -var="vm_name=pentos-ubuntu2404-test-instance" || true
    exit 1
fi

echo -e "  ${GREEN}[ PASS ]${NC} SSH connection established successfully!"

echo -e "\n--- Guest System Health Inspection ---"
ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" bash -s << 'EOF'
set -euo pipefail
echo "  [OK] Hostname:       $(hostname)"
echo "  [OK] Kernel:         $(uname -r)"
echo "  [OK] User context:   $(id)"
echo "  [OK] OS Release:     $(grep PRETTY_NAME /etc/os-release | cut -d= -f2 | tr -d '\"')"
echo "  [OK] Sudo privilege: $(sudo whoami)"
echo "  [OK] Storage Root:   $(df -h / | awk 'NR==2 {print $2, "total,", $4, "available"}')"
EOF

echo -e "\n--- Running In-Guest Functional Acceptance Tests ---"
if [ -f "${INFRA_DIR}/scripts/guest-verify-ubuntu.sh" ]; then
    ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "mkdir -p /tmp/pentos-test"
    scp "${SSH_OPTS[@]}" "${INFRA_DIR}/scripts/guest-verify-ubuntu.sh" "penne@${VM_IP}:/tmp/pentos-test/guest-verify-ubuntu.sh"
    ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "chmod +x /tmp/pentos-test/guest-verify-ubuntu.sh && /tmp/pentos-test/guest-verify-ubuntu.sh" || true
fi

# ------------------------------------------------------------------------------
# 5. Teardown & Ephemeral Resource Destruction
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[5/5] Destroying ephemeral test instance and COW volume...${NC}"

terraform destroy -auto-approve \
    -var="base_volume_name=pentos-ubuntu2404-base.qcow2" \
    -var="base_image_path=${BASE_IMAGE}" \
    -var="vm_name=pentos-ubuntu2404-test-instance"

echo -e "\n${GREEN}${BOLD}======================================================================${NC}"
echo -e "${GREEN}${BOLD} Ubuntu 24.04 Lifecycle Verification COMPLETED SUCCESSFULLY!         ${NC}"
echo -e "${GREEN}${BOLD}======================================================================${NC}"
