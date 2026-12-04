#!/usr/bin/env bash
# ==============================================================================
# infra/ubuntu/scripts/run-scap-audit-ubuntu.sh
# PentOS Ubuntu 24.04 SCAP Lockdown & Compliance Audit Orchestrator
#
# Workflow:
#   1. Spin up ephemeral Libvirt test VM via Terraform
#   2. Install OpenSCAP scanner and native SSG package suite (ssg-debderived)
#   3. Discover available native datastreams & profiles (CIS / Standard)
#   4. Execute Pre-Lockdown SCAP Baseline Audit
#   5. Execute PentOS Security Lockdown Suite & OpenSCAP Automated Remediation
#   6. Execute Post-Lockdown SCAP Audit
#   7. Extract reports (HTML, XML, ARF) to host under audit/ubuntu2404/
#   8. Teardown ephemeral VM domain and storage overlay
# ==============================================================================

set -euo pipefail

ARCHIVE_GOLD=false
for arg in "$@"; do
    case "${arg}" in
        --archive-gold) ARCHIVE_GOLD=true ;;
    esac
done

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
INFRA_DIR="${PROJECT_ROOT}/infra/ubuntu"
COMMON_INFRA_DIR="${PROJECT_ROOT}/infra/common"
TERRAFORM_DIR="${INFRA_DIR}/terraform"
LOCKDOWNS_DIR="${PROJECT_ROOT}/lockdowns"
HOST_AUDIT_DIR="${PROJECT_ROOT}/audit/ubuntu2404"
IMAGES_DIR="${COMMON_INFRA_DIR}/images"
BASE_IMAGE="${IMAGES_DIR}/pentos-ubuntu2404-base.qcow2"

mkdir -p "${HOST_AUDIT_DIR}"

echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} PentOS Ubuntu 24.04: SCAP Native SSG Lockdown & Audit Orchestration  ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

# ------------------------------------------------------------------------------
# 1. Ephemeral VM Deployment via Terraform
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/6] Deploying ephemeral Ubuntu 24.04 VM via Terraform...${NC}"
cd "${TERRAFORM_DIR}"
virsh pool-refresh pentos >/dev/null 2>&1 || true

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
echo -e "  ${GREEN}[ PASS ]${NC} Ephemeral VM online at ${BOLD}${VM_IP}${NC}"

# ------------------------------------------------------------------------------
# 2. SSH Readiness Handshake
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[2/6] Waiting for SSH daemon readiness...${NC}"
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
for attempt in {1..40}; do
    if ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "echo 'SSH_PONG'" 2>/dev/null | grep -q "SSH_PONG"; then
        SSH_READY=true
        break
    fi
    sleep 3
done

if [ "${SSH_READY}" = false ]; then
    echo -e "  ${RED}[ FAIL ] SSH connection timed out on ${VM_IP}${NC}"
    terraform destroy -auto-approve \
        -var="base_volume_name=pentos-ubuntu2404-base.qcow2" \
        -var="base_image_path=${BASE_IMAGE}" \
        -var="vm_name=pentos-ubuntu2404-test-instance" || true
    exit 1
fi
echo -e "  ${GREEN}[ PASS ]${NC} SSH authenticated as 'penne'!"

# Function to run teardown safely on exit
BECOME_PASS_FILE=""
cleanup() {
    if [[ -n "${BECOME_PASS_FILE}" && -f "${BECOME_PASS_FILE}" ]]; then
        rm -f "${BECOME_PASS_FILE}"
    fi
    echo -e "\n${BOLD}[Teardown] Destroying ephemeral Terraform resources...${NC}"
    cd "${TERRAFORM_DIR}"
    terraform destroy -auto-approve \
        -var="base_volume_name=pentos-ubuntu2404-base.qcow2" \
        -var="base_image_path=${BASE_IMAGE}" \
        -var="vm_name=pentos-ubuntu2404-test-instance" || true
}
trap cleanup EXIT

# ------------------------------------------------------------------------------
# 3. Stage DISA SCAP 1.3 Benchmark & Install OpenSCAP / Ansible Prerequisites
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/6] Staging DISA Ubuntu 24.04 SCAP 1.3 benchmark, OpenSCAP & Ansible guest prerequisites...${NC}"
ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "mkdir -p /var/tmp/pentos-lockdown/disa /var/tmp/pentos-audit"
for disa_zip in "${HOST_AUDIT_DIR}"/U_CAN_Ubuntu_24-04_LTS_*STIG_SCAP*.zip; do
    if [ -f "${disa_zip}" ]; then
        echo "  -> Staging DISA benchmark: $(basename "${disa_zip}")"
        scp "${SSH_OPTS[@]}" "${disa_zip}" "penne@${VM_IP}:/var/tmp/pentos-lockdown/disa/"
    fi
done

ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" bash -s << 'EOF'
set -euo pipefail
echo "==> Updating package indices and installing OpenSCAP scanner, unzip, and Ansible guest prerequisites..."
sudo DEBIAN_FRONTEND=noninteractive apt-get update -y
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    openscap-scanner \
    openscap-utils \
    unzip \
    xml-core \
    python3 \
    python3-apt \
    acl \
    sudo
sudo mkdir -p /usr/local/share/scap/disa
for z in /var/tmp/pentos-lockdown/disa/U_CAN_Ubuntu_24-04_LTS_*STIG_SCAP*.zip; do
    if [ -f "$z" ]; then
        sudo unzip -oq "$z" -d /usr/local/share/scap/disa
    fi
done
EOF

# ------------------------------------------------------------------------------
# 4. Profile Discovery & Pre-Lockdown Baseline Scan
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[4/6] Inspecting DISA Ubuntu 24.04 SCAP 1.3 datastream and executing Pre-Lockdown Baseline Audit...${NC}"

ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" bash -s << 'EOF'
set -euo pipefail
DISA_DIR="/usr/local/share/scap/disa"
CONTENT_DIR="/usr/share/xml/scap/ssg/content"

# Prefer public DISA Ubuntu 24.04 LTS SCAP 1.3 Benchmark, fallback to native ssg-ubuntu2404-ds.xml
DATASTREAM=""
for candidate in \
    $(find "${DISA_DIR}" -maxdepth 2 -name "U_CAN_Ubuntu_24-04_LTS_*STIG_SCAP*.xml" 2>/dev/null | sort -V -r) \
    "${CONTENT_DIR}/ssg-ubuntu2404-ds.xml"; do
    if [ -f "${candidate}" ]; then
        DATASTREAM="${candidate}"
        break
    fi
done

if [ -z "${DATASTREAM}" ]; then
    echo "ERROR: No native Ubuntu 24.04 SCAP datastream found. Place U_CAN_Ubuntu_24-04_LTS_*_STIG_SCAP_1-3_Benchmark.zip in audit/ubuntu2404/."
    exit 1
fi

echo "==> Selected Datastream: ${DATASTREAM}"
echo "${DATASTREAM}" > /var/tmp/pentos-audit/datastream_path.txt

echo "==> Discovered Profiles:"
oscap info "${DATASTREAM}" | grep -E 'Id:.*profile' || true

# Choose DISA MAC-1 Sensitive by default (or SSG 24.04 STIG/CIS)
TARGET_PROFILE=""
if oscap info "${DATASTREAM}" | grep -q "xccdf_mil.disa.stig_profile_MAC-1_Sensitive"; then
    TARGET_PROFILE="xccdf_mil.disa.stig_profile_MAC-1_Sensitive"
elif oscap info "${DATASTREAM}" | grep -q "xccdf_org.ssgproject.content_profile_stig"; then
    TARGET_PROFILE="xccdf_org.ssgproject.content_profile_stig"
elif oscap info "${DATASTREAM}" | grep -q "xccdf_org.ssgproject.content_profile_cis_level1_workstation"; then
    TARGET_PROFILE="xccdf_org.ssgproject.content_profile_cis_level1_workstation"
else
    TARGET_PROFILE=$(oscap info "${DATASTREAM}" | awk '/Id:.*profile/ {print $2; exit}')
fi

echo "==> Selected Target Profile: ${TARGET_PROFILE}"
echo "${TARGET_PROFILE}" > /var/tmp/pentos-audit/target_profile.txt

echo "==> Executing Pre-Lockdown Baseline Scan..."
set +e
sudo oscap xccdf eval \
    --profile "${TARGET_PROFILE}" \
    --report /var/tmp/pentos-audit/pre-lockdown-report.html \
    --results /var/tmp/pentos-audit/pre-lockdown-results.xml \
    "${DATASTREAM}" > /var/tmp/pentos-audit/pre-lockdown.log 2>&1
PRE_EXIT=$?
set -e
echo "==> Pre-lockdown audit finished (oscap exit code: ${PRE_EXIT})."
EOF

# ------------------------------------------------------------------------------
# 5. Execute DISA STIG Lockdown (Ansible ubuntu24-stig) & Post-Lockdown Audit
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[5/6] Executing PentOS Security Hardening Suite (Ansible ubuntu24-stig) & Post-Lockdown Audit...${NC}"

ANSIBLE_PLAYBOOK="${LOCKDOWNS_DIR}/ansible/pentos-ubuntu24-stig.yml"
ANSIBLE_ROLE_DIR="${LOCKDOWNS_DIR}/ansible/ubuntu24-stig"
VM_SUDO_PASS="${PENTOS_VM_SUDO_PASS:-pentest}"

if command -v ansible-playbook >/dev/null 2>&1 && [ -f "${ANSIBLE_PLAYBOOK}" ] && [ -d "${ANSIBLE_ROLE_DIR}" ]; then
    echo "==> [A] Running Ansible DISA STIG role (ubuntu24-stig) against ${VM_IP}..."
    BECOME_PASS_FILE="$(mktemp)"
    chmod 600 "${BECOME_PASS_FILE}"
    printf '%s\n' "${VM_SUDO_PASS}" > "${BECOME_PASS_FILE}"

    ANSIBLE_SSH_ARGS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"
    ANSIBLE_CMD=(
        ansible-playbook
        -i "${VM_IP},"
        -u penne
        --become
        --become-password-file "${BECOME_PASS_FILE}"
        --ssh-common-args "${ANSIBLE_SSH_ARGS}"
        "${ANSIBLE_PLAYBOOK}"
    )
    if [ -f "${SSH_KEY}" ]; then
        ANSIBLE_CMD+=(--private-key "${SSH_KEY}")
    fi

    ANSIBLE_ROLES_PATH="${LOCKDOWNS_DIR}/ansible" \
    ANSIBLE_HOST_KEY_CHECKING=False \
    ANSIBLE_PIPELINING=True \
    ANSIBLE_STDOUT_CALLBACK=default \
        "${ANSIBLE_CMD[@]}" 2>&1 | tee "${HOST_AUDIT_DIR}/ansible-lockdown.log"

    echo "==> [B] Rebooting hardened VM to activate kernel/auditd/sysctl/sshd STIG settings..."
    ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "printf '%s\n' '${VM_SUDO_PASS}' | sudo -S systemctl reboot" >/dev/null 2>&1 || true
    sleep 8
    SSH_READY=false
    for attempt in {1..45}; do
        if ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "echo 'SSH_PONG'" 2>/dev/null | grep -q "SSH_PONG"; then
            SSH_READY=true
            break
        fi
        sleep 3
    done
    if [ "${SSH_READY}" = false ]; then
        echo -e "  ${RED}[ FAIL ] VM failed to return over SSH after STIG hardening reboot!${NC}"
        exit 1
    fi
    echo -e "  ${GREEN}[ PASS ]${NC} Hardened VM rebooted and SSH re-established."
else
    echo -e "${RED}[ FAIL ] ansible-playbook or ${ANSIBLE_ROLE_DIR} not found. Run 'git submodule update --init --recursive'.${NC}"
    exit 1
fi

ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" VM_SUDO_PASS="${VM_SUDO_PASS}" bash -s << 'EOF'
set -euo pipefail
run_sudo() {
    printf '%s\n' "${VM_SUDO_PASS}" | sudo -S -p '' "$@"
}

DATASTREAM=$(cat /var/tmp/pentos-audit/datastream_path.txt)
TARGET_PROFILE=$(cat /var/tmp/pentos-audit/target_profile.txt)

echo "==> [C] Executing Post-Lockdown SCAP Compliance Audit..."
set +e
run_sudo oscap xccdf eval \
    --profile "${TARGET_PROFILE}" \
    --report /var/tmp/pentos-audit/post-lockdown-report.html \
    --results /var/tmp/pentos-audit/post-lockdown-results.xml \
    --results-arf /var/tmp/pentos-audit/post-lockdown-arf.xml \
    "${DATASTREAM}" > /var/tmp/pentos-audit/post-lockdown.log 2>&1
POST_EXIT=$?
set -e
echo "==> Post-lockdown audit finished (oscap exit code: ${POST_EXIT})."

# Set read permissions for SCP extraction
run_sudo chmod -R 0644 /var/tmp/pentos-audit/* || true
run_sudo chmod 0755 /var/tmp/pentos-audit || true
EOF

# ------------------------------------------------------------------------------
# 6. Extract Audit Artifacts to Host
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[6/6] Extracting SCAP audit reports to host directory (${HOST_AUDIT_DIR})...${NC}"

scp "${SSH_OPTS[@]}" "penne@${VM_IP}:/var/tmp/pentos-audit/*" "${HOST_AUDIT_DIR}/"

echo -e "  ${GREEN}[ PASS ]${NC} All audit files successfully copied to ${HOST_AUDIT_DIR}:"
ls -lh "${HOST_AUDIT_DIR}"

# Generate human-readable audit summary
cat << EOF > "${HOST_AUDIT_DIR}/AUDIT_SUMMARY.md"
# PentOS Ubuntu 24.04 SCAP Compliance & Lockdown Audit Summary

- **Execution Date**: $(date -u +"%Y-%m-%d %H:%M:%SZ")
- **Target OS**: Ubuntu 24.04 LTS (Noble Numbat)
- **SCAP Datastream**: $(cat "${HOST_AUDIT_DIR}/datastream_path.txt" 2>/dev/null || echo "Unknown")
- **Target Profile**: $(cat "${HOST_AUDIT_DIR}/target_profile.txt" 2>/dev/null || echo "Unknown")

## Extracted Artifacts
- **Pre-Lockdown HTML Report**: [pre-lockdown-report.html](pre-lockdown-report.html)
- **Pre-Lockdown Results XML**: [pre-lockdown-results.xml](pre-lockdown-results.xml)
- **Post-Lockdown HTML Report**: [post-lockdown-report.html](post-lockdown-report.html)
- **Post-Lockdown Results XML**: [post-lockdown-results.xml](post-lockdown-results.xml)
- **Post-Lockdown ARF XML**: [post-lockdown-arf.xml](post-lockdown-arf.xml)
- **Remediation Execution Log**: [remediation.log](remediation.log)
- **Post-Lockdown Log**: [post-lockdown.log](post-lockdown.log)

EOF

if [ "${ARCHIVE_GOLD}" = true ]; then
    echo -e "\n${BOLD}[7/7] Generalizing DISA STIG-hardened VM and archiving Golden QCOW2...${NC}"
    ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" VM_SUDO_PASS="${VM_SUDO_PASS}" bash -s << 'GENEOF' || true
set -e
run_sudo() {
    printf '%s\n' "${VM_SUDO_PASS}" | sudo -S -p '' "$@"
}
run_sudo rm -rf /var/tmp/pentos-lockdown /var/tmp/pentos-audit
run_sudo truncate -s 0 /etc/machine-id
run_sudo rm -f /var/lib/dbus/machine-id
run_sudo cloud-init clean --logs --seed || true
run_sudo sync
GENEOF
    virsh shutdown pentos-ubuntu2404-test-instance >/dev/null 2>&1 || true
    for _ in {1..30}; do
        state=$(virsh domstate pentos-ubuntu2404-test-instance 2>/dev/null || echo "shut off")
        if [[ "${state}" == *"shut off"* ]]; then
            break
        fi
        sleep 2
    done
    virsh destroy pentos-ubuntu2404-test-instance >/dev/null 2>&1 || true
    sudo chmod 644 "${IMAGES_DIR}/pentos-ubuntu-test-vm.qcow2" 2>/dev/null || true
    "${INFRA_DIR}/scripts/create-gold-image-ubuntu.sh" "${IMAGES_DIR}/pentos-ubuntu-test-vm.qcow2"
fi

echo -e "\n${GREEN}${BOLD}======================================================================${NC}"
echo -e "${GREEN}${BOLD} PentOS Ubuntu 24.04 SCAP Lockdown & Audit Completed Successfully!    ${NC}"
echo -e "${GREEN}${BOLD} Reports saved to: ${HOST_AUDIT_DIR}                                   ${NC}"
echo -e "${GREEN}${BOLD}======================================================================${NC}"
