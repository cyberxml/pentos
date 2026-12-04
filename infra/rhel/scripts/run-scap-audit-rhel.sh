#!/usr/bin/env bash
# ==============================================================================
# infra/rhel/scripts/run-scap-audit-rhel.sh
# PentOS CentOS Stream 10 / RHEL 10 STIG Lockdown & SCAP Audit Orchestrator
#
# Workflow:
#   1. Spin up ephemeral Libvirt VM from pentos-centos10-base.qcow2 via Terraform
#   2. Install OpenSCAP scanner, SSG content & Ansible guest prerequisites
#   3. Execute Pre-Lockdown OpenSCAP Baseline Audit
#   4. Execute DISA STIG Lockdown via Ansible (lockdowns/ansible/cs10-stig)
#   5. Reboot hardened VM to activate kernel/auditd/sysctl/sshd/crypto STIG settings
#   6. Execute Post-Lockdown OpenSCAP Audit & harvest reports to audit/centos10/
#   7. Optionally (--archive-gold) generalize & archive pentos-centos10-<VERSION>.qcow2
#   8. Teardown ephemeral VM domain and COW overlay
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
INFRA_DIR="${PROJECT_ROOT}/infra/rhel"
COMMON_INFRA_DIR="${PROJECT_ROOT}/infra/common"
TERRAFORM_DIR="${INFRA_DIR}/terraform"
LOCKDOWNS_DIR="${PROJECT_ROOT}/lockdowns"
HOST_AUDIT_DIR="${PROJECT_ROOT}/audit/centos10"
IMAGES_DIR="${COMMON_INFRA_DIR}/images"
BASE_IMAGE="${IMAGES_DIR}/pentos-centos10-base.qcow2"

mkdir -p "${HOST_AUDIT_DIR}"

echo -e "${BLUE}${BOLD}======================================================================${NC}"
echo -e "${BLUE}${BOLD} PentOS CentOS 10: cs10-stig Ansible Lockdown & SCAP Audit Pipeline  ${NC}"
echo -e "${BLUE}${BOLD}======================================================================${NC}"

if [ ! -f "${BASE_IMAGE}" ]; then
    echo -e "${RED}[ FAIL ] Base image not found: ${BASE_IMAGE}${NC}"
    exit 1
fi

# ------------------------------------------------------------------------------
# 1. Ephemeral VM Deployment via Terraform
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/6] Deploying ephemeral CentOS 10 VM via Terraform...${NC}"
virsh destroy pentos-centos10-test-instance >/dev/null 2>&1 || true
virsh undefine pentos-centos10-test-instance --nvram >/dev/null 2>&1 || virsh undefine pentos-centos10-test-instance >/dev/null 2>&1 || true

cd "${TERRAFORM_DIR}"
terraform init -upgrade >/dev/null
virsh pool-refresh pentos >/dev/null 2>&1 || true
terraform apply -auto-approve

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
    terraform destroy -auto-approve || true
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
    terraform destroy -auto-approve || true
    exit 1
fi
echo -e "  ${GREEN}[ PASS ]${NC} SSH authenticated as 'penne'!"

BECOME_PASS_FILE=""
cleanup() {
    if [[ -n "${BECOME_PASS_FILE}" && -f "${BECOME_PASS_FILE}" ]]; then
        rm -f "${BECOME_PASS_FILE}"
    fi
    echo -e "\n${BOLD}[Teardown] Destroying ephemeral Terraform resources...${NC}"
    cd "${TERRAFORM_DIR}"
    terraform destroy -auto-approve || true
}
trap cleanup EXIT

# ------------------------------------------------------------------------------
# 3. Stage DISA Benchmark & Install Guest Prerequisites
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/6] Staging DISA RHEL 10 benchmark & guest prerequisites...${NC}"
ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" "mkdir -p /tmp/pentos-lockdown/disa /tmp/pentos-audit"
for disa_zip in "${HOST_AUDIT_DIR}"/U_RHEL_10_*STIG_SCAP*.zip; do
    if [ -f "${disa_zip}" ]; then
        echo "  -> Staging DISA benchmark: $(basename "${disa_zip}")"
        scp "${SSH_OPTS[@]}" "${disa_zip}" "penne@${VM_IP}:/tmp/pentos-lockdown/disa/"
    fi
done

ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" bash -s << 'EOF'
set -euo pipefail
echo "==> Installing OpenSCAP scanner, SSG content, and Ansible guest prerequisites..."
sudo dnf install -y \
    python3 \
    python3-dnf \
    acl \
    sudo \
    openscap-scanner \
    openscap-utils \
    scap-security-guide \
    xml-common \
    unzip
sudo mkdir -p /usr/local/share/scap/disa
for z in /tmp/pentos-lockdown/disa/U_RHEL_10_*STIG_SCAP*.zip; do
    if [ -f "$z" ]; then
        sudo unzip -oq "$z" -d /usr/local/share/scap/disa
    fi
done
if [ -f /usr/share/xml/scap/ssg/content/ssg-cs10-ds.xml ] && [ ! -f /usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml ]; then
    sudo ln -sf /usr/share/xml/scap/ssg/content/ssg-cs10-ds.xml /usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml
fi
EOF

# ------------------------------------------------------------------------------
# 4. Profile Discovery & Pre-Lockdown Baseline Scan
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[4/6] Discovering CentOS Stream 10 SCAP datastream and running Pre-Lockdown Baseline Audit...${NC}"

ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" bash -s << 'EOF'
set -euo pipefail
CONTENT_DIR="/usr/share/xml/scap/ssg/content"
DISA_DIR="/usr/local/share/scap/disa"

# Prefer native ssg-cs10-ds.xml (matches CentOS Stream 10 CPEs and cs10-stig role)
DATASTREAM=""
for candidate in \
    "${CONTENT_DIR}/ssg-cs10-ds.xml" \
    "${CONTENT_DIR}/ssg-rhel10-ds.xml" \
    $(find "${DISA_DIR}" -maxdepth 2 -name "U_RHEL_10_*STIG_SCAP*.xml" 2>/dev/null | sort -V -r); do
    if [ -f "${candidate}" ]; then
        DATASTREAM="${candidate}"
        break
    fi
done

if [ -z "${DATASTREAM}" ]; then
    echo "ERROR: No CentOS 10 / RHEL 10 SCAP datastream found."
    exit 1
fi

echo "==> Selected Datastream: ${DATASTREAM}"
echo "${DATASTREAM}" > /tmp/pentos-audit/datastream_path.txt

TARGET_PROFILE=""
if oscap info "${DATASTREAM}" | grep -q "xccdf_org.ssgproject.content_profile_stig"; then
    TARGET_PROFILE="xccdf_org.ssgproject.content_profile_stig"
elif oscap info "${DATASTREAM}" | grep -q "xccdf_mil.disa.stig_profile_MAC-1_Sensitive"; then
    TARGET_PROFILE="xccdf_mil.disa.stig_profile_MAC-1_Sensitive"
else
    TARGET_PROFILE=$(oscap info "${DATASTREAM}" | awk '/Id:.*profile/ {print $2; exit}')
fi

echo "==> Selected Target Profile: ${TARGET_PROFILE}"
echo "${TARGET_PROFILE}" > /tmp/pentos-audit/target_profile.txt

echo "==> Executing Pre-Lockdown Baseline Scan..."
set +e
sudo oscap xccdf eval \
    --profile "${TARGET_PROFILE}" \
    --report /tmp/pentos-audit/pre-lockdown-report.html \
    --results /tmp/pentos-audit/pre-lockdown-results.xml \
    "${DATASTREAM}" > /tmp/pentos-audit/pre-lockdown.log 2>&1
PRE_EXIT=$?
set -e
echo "==> Pre-lockdown audit finished (oscap exit code: ${PRE_EXIT})."
EOF

# ------------------------------------------------------------------------------
# 5. Execute DISA STIG Lockdown (Ansible cs10-stig) & Post-Lockdown Audit
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[5/6] Executing PentOS Security Hardening Suite (Ansible cs10-stig) & Post-Lockdown Audit...${NC}"

ANSIBLE_PLAYBOOK="${LOCKDOWNS_DIR}/ansible/pentos-centos10-stig.yml"
ANSIBLE_ROLE_DIR="${LOCKDOWNS_DIR}/ansible/cs10-stig"
VM_SUDO_PASS="${PENTOS_VM_SUDO_PASS:-pentest}"

if ! command -v ansible-playbook >/dev/null 2>&1; then
    echo -e "${RED}[ FAIL ] ansible-playbook not found on host!${NC}"
    exit 1
fi
if [ ! -f "${ANSIBLE_PLAYBOOK}" ] || [ ! -d "${ANSIBLE_ROLE_DIR}" ]; then
    echo -e "${RED}[ FAIL ] Missing ${ANSIBLE_PLAYBOOK} or ${ANSIBLE_ROLE_DIR}!${NC}"
    exit 1
fi

echo "==> [A] Running Ansible DISA STIG role (cs10-stig) against ${VM_IP}..."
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
ANSIBLE_STDOUT_CALLBACK=default \
    "${ANSIBLE_CMD[@]}" 2>&1 | tee "${HOST_AUDIT_DIR}/ansible-lockdown.log"

echo "==> [B] Rebooting hardened VM to activate kernel/auditd/sysctl/sshd/crypto STIG settings..."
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

ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" VM_SUDO_PASS="${VM_SUDO_PASS}" bash -s << 'EOF'
set -euo pipefail
run_sudo() {
    printf '%s\n' "${VM_SUDO_PASS}" | sudo -S -p '' "$@"
}

DATASTREAM=$(cat /tmp/pentos-audit/datastream_path.txt)
TARGET_PROFILE=$(cat /tmp/pentos-audit/target_profile.txt)

echo "==> [C] Executing Post-Lockdown SCAP Compliance Audit..."
set +e
run_sudo oscap xccdf eval \
    --profile "${TARGET_PROFILE}" \
    --report /tmp/pentos-audit/pentos-centos10-scap-report.html \
    --results /tmp/pentos-audit/pentos-centos10-scap-results.xml \
    --results-arf /tmp/pentos-audit/pentos-centos10-scap-arf.xml \
    "${DATASTREAM}" > /tmp/pentos-audit/post-lockdown.log 2>&1
POST_EXIT=$?
set -e
echo "==> Post-lockdown audit finished (oscap exit code: ${POST_EXIT})."

# Set read permissions for SCP extraction
run_sudo chmod -R 0644 /tmp/pentos-audit/* || true
run_sudo chmod 0755 /tmp/pentos-audit || true
EOF

# ------------------------------------------------------------------------------
# 6. Extract Audit Artifacts to Host
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[6/6] Extracting SCAP audit reports to host directory (${HOST_AUDIT_DIR})...${NC}"

scp "${SSH_OPTS[@]}" "penne@${VM_IP}:/tmp/pentos-audit/*" "${HOST_AUDIT_DIR}/"

echo -e "  ${GREEN}[ PASS ]${NC} All audit files successfully copied to ${HOST_AUDIT_DIR}:"
ls -lh "${HOST_AUDIT_DIR}"

# Generate human-readable audit summary
cat << EOF > "${HOST_AUDIT_DIR}/AUDIT_SUMMARY.md"
# PentOS RHEL 10 / CentOS Stream 10 SCAP Compliance & Lockdown Audit Summary

- **Execution Date**: $(date -u +"%Y-%m-%d %H:%M:%SZ")
- **Target OS**: CentOS Stream 10 / Red Hat Enterprise Linux 10
- **Hardening Role**: \`lockdowns/ansible/cs10-stig\` (with \`lockdowns/ansible/pentos-centos10-vars.yml\`)
- **SCAP Datastream**: $(cat "${HOST_AUDIT_DIR}/datastream_path.txt" 2>/dev/null || echo "Unknown")
- **Target Profile**: $(cat "${HOST_AUDIT_DIR}/target_profile.txt" 2>/dev/null || echo "Unknown")

## Extracted Artifacts
- **Pre-Lockdown HTML Report**: [pre-lockdown-report.html](pre-lockdown-report.html)
- **Pre-Lockdown Results XML**: [pre-lockdown-results.xml](pre-lockdown-results.xml)
- **Ansible Lockdown Log**: [ansible-lockdown.log](ansible-lockdown.log)
- **Post-Lockdown HTML Report**: [pentos-centos10-scap-report.html](pentos-centos10-scap-report.html)
- **Post-Lockdown Results XML**: [pentos-centos10-scap-results.xml](pentos-centos10-scap-results.xml)
- **Post-Lockdown ARF XML**: [pentos-centos10-scap-arf.xml](pentos-centos10-scap-arf.xml)
- **Post-Lockdown Log**: [post-lockdown.log](post-lockdown.log)

EOF

if [ "${ARCHIVE_GOLD}" = true ]; then
    echo -e "\n${BOLD}[7/7] Generalizing DISA STIG-hardened VM and archiving Golden QCOW2...${NC}"
    ssh "${SSH_OPTS[@]}" "penne@${VM_IP}" VM_SUDO_PASS="${VM_SUDO_PASS}" bash -s << 'GENEOF' || true
set -e
run_sudo() {
    printf '%s\n' "${VM_SUDO_PASS}" | sudo -S -p '' "$@"
}
run_sudo rm -rf /tmp/pentos-lockdown /tmp/pentos-audit
run_sudo truncate -s 0 /etc/machine-id
run_sudo rm -f /var/lib/dbus/machine-id
run_sudo cloud-init clean --logs --seed || true
run_sudo sync
GENEOF
    virsh shutdown pentos-centos10-test-instance >/dev/null 2>&1 || true
    for _ in {1..30}; do
        state=$(virsh domstate pentos-centos10-test-instance 2>/dev/null || echo "shut off")
        if [[ "${state}" == *"shut off"* ]]; then
            break
        fi
        sleep 2
    done
    virsh destroy pentos-centos10-test-instance >/dev/null 2>&1 || true
    sudo chmod 644 "${IMAGES_DIR}/pentos-test-vm.qcow2" 2>/dev/null || true
    "${INFRA_DIR}/scripts/create-gold-image.sh" "${IMAGES_DIR}/pentos-test-vm.qcow2"
fi

echo -e "\n${GREEN}${BOLD}======================================================================${NC}"
echo -e "${GREEN}${BOLD} PentOS CentOS 10 cs10-stig Lockdown & Audit Completed Successfully!  ${NC}"
echo -e "${GREEN}${BOLD} Reports saved to: ${HOST_AUDIT_DIR}                                   ${NC}"
echo -e "${GREEN}${BOLD}======================================================================${NC}"
