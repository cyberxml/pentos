#!/usr/bin/env bash
# ==============================================================================
# infra/ubuntu/scripts/build-live-iso-ubuntu.sh
# PentOS Ubuntu 24.04 LTS Live Desktop & Installer Hybrid ISO Builder
#
# Transforms the hardened, audited pentos-ubuntu2404-<VERSION>.qcow2 golden image
# into a bootable, installable hybrid Live ISO (SquashFS + Casper + Calamares)
# that can be copied directly via dd to a USB flash drive.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
PENTOS_VERSION="$(tr -d '[:space:]' < "${PROJECT_ROOT}/VERSION.txt" 2>/dev/null || echo "v0.1.0")"
INFRA_DIR="${PROJECT_ROOT}/infra/ubuntu"
COMMON_IMAGES_DIR="${PROJECT_ROOT}/infra/common/images"
BASE_ISO="${PROJECT_ROOT}/img/ubuntu-24.04.5.1-desktop-amd64.iso"

GOLD_QCOW2="${COMMON_IMAGES_DIR}/pentos-ubuntu2404-${PENTOS_VERSION}.qcow2"
if [ ! -f "${GOLD_QCOW2}" ]; then
    GOLD_QCOW2="${COMMON_IMAGES_DIR}/pentos-ubuntu2404-base.qcow2"
fi

OUTPUT_ISO="${COMMON_IMAGES_DIR}/pentos-ubuntu2404-live-${PENTOS_VERSION}.iso"
CHECKSUM_FILE="${COMMON_IMAGES_DIR}/pentos-ubuntu2404-live-${PENTOS_VERSION}.iso.sha256"
MANIFEST_FILE="${COMMON_IMAGES_DIR}/pentos-ubuntu2404-live-${PENTOS_VERSION}.json"

BUILD_DIR=$(mktemp -d /tmp/pentos-ubuntu-live-build.XXXXXX)
MNT_DIR="${BUILD_DIR}/mnt"
ISO_DIR="${BUILD_DIR}/iso"
ROOTFS_DIR="${BUILD_DIR}/rootfs"

NBD_DEV=""

echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Initiating Live Hybrid ISO Build..."
echo "======================================================================"
echo "==> Source Image: ${GOLD_QCOW2}"
echo "==> Output ISO:   ${OUTPUT_ISO}"
echo "==> Working Dir:  ${BUILD_DIR}"

cleanup() {
    echo -e "\n==> Cleaning up build resources..."
    set +e
    if [ -d "${MNT_DIR}" ]; then
        for mp in "${MNT_DIR}/dev/pts" "${MNT_DIR}/dev" "${MNT_DIR}/sys" "${MNT_DIR}/proc" \
                  "${MNT_DIR}/boot/efi" "${MNT_DIR}/boot" "${MNT_DIR}/var/log/audit" "${MNT_DIR}/var/log" \
                  "${MNT_DIR}/var" "${MNT_DIR}/home" "${MNT_DIR}/tmp" "${MNT_DIR}"; do
            if mountpoint -q "${mp}" 2>/dev/null; then
                sudo umount -f -l "${mp}" 2>/dev/null || true
            fi
        done
    fi
    sudo vgchange -an vg_pentos 2>/dev/null || true
    for dm in $(sudo dmsetup ls 2>/dev/null | grep vg_pentos | awk '{print $1}'); do
        sudo dmsetup remove -f "$dm" 2>/dev/null || true
    done
    if [ -n "${NBD_DEV}" ]; then
        sudo partx -d "${NBD_DEV}" 2>/dev/null || true
        sudo qemu-nbd --disconnect "${NBD_DEV}" 2>/dev/null || true
    fi
    if [ -d "${BUILD_DIR}" ]; then
        rm -rf "${BUILD_DIR}" 2>/dev/null || true
    fi
    echo "==> Cleanup complete."
}
trap cleanup EXIT

# ------------------------------------------------------------------------------
# 1. Prerequisite Verification
# ------------------------------------------------------------------------------
echo "==> [1/7] Verifying build prerequisites..."
for tool in qemu-nbd mksquashfs xorriso 7z sha256sum; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "ERROR: Required tool '${tool}' is not installed."
        exit 1
    fi
done

if [ ! -f "${GOLD_QCOW2}" ]; then
    echo "ERROR: Golden image '${GOLD_QCOW2}' not found!"
    exit 1
fi

sudo modprobe nbd max_part=16 2>/dev/null || true

# Find free NBD device
for dev in /dev/nbd{0..15}; do
    dev_name=$(basename "${dev}")
    if [ -f "/sys/block/${dev_name}/size" ] && [ "$(cat "/sys/block/${dev_name}/size")" -eq 0 ]; then
        NBD_DEV="${dev}"
        break
    fi
done

if [ -z "${NBD_DEV}" ]; then
    echo "ERROR: No available /dev/nbd device found."
    exit 1
fi

mkdir -p "${MNT_DIR}" "${ISO_DIR}" "${ROOTFS_DIR}"

# ------------------------------------------------------------------------------
# 2. Mount Golden QCOW2 Image via Ephemeral CoW Overlay (keeps Golden QCOW2 immutable)
# ------------------------------------------------------------------------------
echo "==> [2/7] Creating CoW overlay and attaching golden image via ${NBD_DEV}..."
LIVE_OVERLAY="${BUILD_DIR}/live-overlay.qcow2"
qemu-img create -f qcow2 -b "${GOLD_QCOW2}" -F qcow2 "${LIVE_OVERLAY}" >/dev/null
sudo qemu-nbd --connect="${NBD_DEV}" "${LIVE_OVERLAY}"
sleep 2
sudo partx -u "${NBD_DEV}" 2>/dev/null || true

if sudo vgscan 2>/dev/null | grep -q "vg_pentos"; then
    echo "==> Detected LVM volume group vg_pentos..."
    sudo vgchange -ay vg_pentos >/dev/null 2>&1 || true
    sudo mount /dev/vg_pentos/lv_root "${MNT_DIR}"
    sudo mount "${NBD_DEV}p3" "${MNT_DIR}/boot" 2>/dev/null || true
    sudo mount "${NBD_DEV}p1" "${MNT_DIR}/boot/efi" 2>/dev/null || true
    sudo mount /dev/vg_pentos/lv_var "${MNT_DIR}/var" 2>/dev/null || true
    sudo mount /dev/vg_pentos/lv_var_log "${MNT_DIR}/var/log" 2>/dev/null || true
    sudo mount /dev/vg_pentos/lv_var_audit "${MNT_DIR}/var/log/audit" 2>/dev/null || true
    sudo mount /dev/vg_pentos/lv_home "${MNT_DIR}/home" 2>/dev/null || true
    sudo mount /dev/vg_pentos/lv_tmp "${MNT_DIR}/tmp" 2>/dev/null || true
elif [ -b "${NBD_DEV}p2" ]; then
    echo "==> Detected standard partition layout on ${NBD_DEV}p2..."
    sudo mount "${NBD_DEV}p2" "${MNT_DIR}"
    if [ -b "${NBD_DEV}p1" ] && [ -d "${MNT_DIR}/boot/efi" ]; then
        sudo mount "${NBD_DEV}p1" "${MNT_DIR}/boot/efi" 2>/dev/null || true
    fi
else
    echo "ERROR: Unable to locate root filesystem partition on ${NBD_DEV}."
    exit 1
fi

echo "==> Golden rootfs mounted successfully at ${MNT_DIR}."

# ------------------------------------------------------------------------------
# 3. Inject Live OS Desktop Configurations & Calamares Installer
# ------------------------------------------------------------------------------
echo "==> [3/7] Injecting Live Desktop configuration and Calamares installer..."

# Install Calamares installer wrapper script
if [ -f "${INFRA_DIR}/live/calamares/pentos-installer" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-installer" "${MNT_DIR}/usr/local/bin/pentos-installer"
    sudo chmod 755 "${MNT_DIR}/usr/local/bin/pentos-installer"
fi

# Install Calamares launcher on live desktop and skel
sudo mkdir -p "${MNT_DIR}/home/penne/Desktop" "${MNT_DIR}/etc/skel/Desktop"
if [ -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" "${MNT_DIR}/home/penne/Desktop/"
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" "${MNT_DIR}/etc/skel/Desktop/"
    sudo mkdir -p "${MNT_DIR}/usr/share/applications"
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" "${MNT_DIR}/usr/share/applications/"
    sudo chmod 644 "${MNT_DIR}/usr/share/applications/pentos-install.desktop"
    sudo chmod +x "${MNT_DIR}/home/penne/Desktop/pentos-install.desktop" "${MNT_DIR}/etc/skel/Desktop/pentos-install.desktop"
    sudo chown -R 1000:1000 "${MNT_DIR}/home/penne/Desktop"
fi

# Deploy Calamares branding and modules settings
sudo mkdir -p "${MNT_DIR}/etc/calamares/branding/pentos"
if [ -d "${MNT_DIR}/usr/share/calamares/branding/default" ]; then
    sudo cp -rn "${MNT_DIR}/usr/share/calamares/branding/default"/* "${MNT_DIR}/etc/calamares/branding/pentos/" 2>/dev/null || true
fi
if [ -f "${INFRA_DIR}/live/calamares/branding.desc" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/branding.desc" "${MNT_DIR}/etc/calamares/branding/pentos/branding.desc"
fi
if [ -f "${INFRA_DIR}/live/calamares/show.qml" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/show.qml" "${MNT_DIR}/etc/calamares/branding/pentos/show.qml"
fi

# Ensure dual BIOS (i386-pc) + UEFI/SecureBoot (x86_64-efi) GRUB & efibootmgr exist in rootfs
if [ ! -f "${MNT_DIR}/usr/lib/grub/x86_64-efi/modinfo.sh" ] || \
   [ ! -d "${MNT_DIR}/usr/lib/grub/x86_64-efi-signed" ] || \
   [ ! -d "${MNT_DIR}/usr/lib/shim" ] || \
   [ ! -x "${MNT_DIR}/usr/bin/efibootmgr" ]; then
    echo "==> Installing UEFI GRUB (x86_64-efi), signed Shim, and efibootmgr into rootfs..."
    sudo mount -t proc proc "${MNT_DIR}/proc"
    sudo mount -t sysfs sysfs "${MNT_DIR}/sys"
    sudo mount --bind /dev "${MNT_DIR}/dev"
    sudo mount --bind /dev/pts "${MNT_DIR}/dev/pts"

    sudo mkdir -p "${MNT_DIR}/run/systemd/resolve"
    sudo cp -Lf /etc/resolv.conf "${MNT_DIR}/run/systemd/resolve/stub-resolv.conf"

    printf '#!/bin/sh\nexit 101\n' | sudo tee "${MNT_DIR}/usr/sbin/policy-rc.d" >/dev/null
    sudo chmod 755 "${MNT_DIR}/usr/sbin/policy-rc.d"

    sudo chroot "${MNT_DIR}" env DEBIAN_FRONTEND=noninteractive \
        apt-get update -y
    sudo chroot "${MNT_DIR}" env DEBIAN_FRONTEND=noninteractive \
        apt-get install -y --no-install-recommends \
        -o Dpkg::Options::="--force-confdef" \
        -o Dpkg::Options::="--force-confold" \
        grub-pc grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed efibootmgr
    sudo chroot "${MNT_DIR}" apt-get clean

    sudo rm -f "${MNT_DIR}/usr/sbin/policy-rc.d"
    sudo rm -rf "${MNT_DIR}/run/systemd"

    for mp in "${MNT_DIR}/dev/pts" "${MNT_DIR}/dev" "${MNT_DIR}/sys" "${MNT_DIR}/proc"; do
        sudo umount -f -l "${mp}" 2>/dev/null || true
    done
fi

if [ ! -f "${MNT_DIR}/usr/lib/grub/x86_64-efi/modinfo.sh" ]; then
    echo "ERROR: /usr/lib/grub/x86_64-efi/modinfo.sh is still missing in rootfs!"
    exit 1
fi

# Deploy settings and all Calamares module configurations
if [ -f "${INFRA_DIR}/live/calamares/settings.conf" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/settings.conf" "${MNT_DIR}/etc/calamares/settings.conf"
fi
sudo mkdir -p "${MNT_DIR}/etc/calamares/modules"
for mod_conf in "${INFRA_DIR}/live/calamares"/*.conf; do
    [ -f "${mod_conf}" ] || continue
    conf_name="$(basename "${mod_conf}")"
    if [ "${conf_name}" != "settings.conf" ]; then
        sudo cp -f "${mod_conf}" "${MNT_DIR}/etc/calamares/modules/${conf_name}"
    fi
done

# Grant passwordless sudo to user penne in the live environment
# Prefix with zz- so it sorts AFTER STIG sudoers rules (last matching rule wins)
sudo mkdir -p "${MNT_DIR}/etc/sudoers.d"
sudo rm -f "${MNT_DIR}/etc/sudoers.d/99-penne-live"
echo "penne ALL=(ALL) NOPASSWD:ALL" | sudo tee "${MNT_DIR}/etc/sudoers.d/zz-99-penne-live" >/dev/null
sudo chmod 0440 "${MNT_DIR}/etc/sudoers.d/zz-99-penne-live"

# Restore dbus-daemon-launch-helper ownership/setuid (required by Calamares kpmcore D-Bus helper)
if sudo test -f "${MNT_DIR}/usr/lib/dbus-1.0/dbus-daemon-launch-helper"; then
    sudo chroot "${MNT_DIR}" chown root:messagebus /usr/lib/dbus-1.0/dbus-daemon-launch-helper || true
    sudo chmod 4754 "${MNT_DIR}/usr/lib/dbus-1.0/dbus-daemon-launch-helper" || true
fi

# Configure Live GDM3 / LightDM autologin for penne
sudo mkdir -p "${MNT_DIR}/etc/gdm3"
cat << 'EOF' | sudo tee "${MNT_DIR}/etc/gdm3/custom.conf" >/dev/null
[daemon]
AutomaticLoginEnable=true
AutomaticLogin=penne
WaylandEnable=true
EOF

# Ensure NetworkManager manages all physical interfaces
cat << 'EOF' | sudo tee "${MNT_DIR}/etc/NetworkManager/conf.d/10-globally-managed-devices.conf" >/dev/null
[keyfile]
unmanaged-devices=none
EOF

# Clean ephemeral machine-id and temp logs
sudo truncate -s 0 "${MNT_DIR}/etc/machine-id"
sudo rm -rf "${MNT_DIR}/var/log/journal"/* 2>/dev/null || true
sudo rm -rf "${MNT_DIR}/tmp"/* "${MNT_DIR}/var/tmp"/* 2>/dev/null || true

# ------------------------------------------------------------------------------
# 4. Extract Signed Boot Structure from Base ISO
# ------------------------------------------------------------------------------
echo "==> [4/7] Extracting EFI and GRUB bootloaders from base ISO..."
if [ -f "${BASE_ISO}" ]; then
    7z x -y "${BASE_ISO}" \
        ".disk/*" \
        "EFI/*" \
        "boot/grub/*" \
        "casper/vmlinuz" \
        "casper/initrd" \
        "-o${ISO_DIR}" >/dev/null
else
    echo "==> Base ISO not found; generating fallback EFI structure from host..."
    mkdir -p "${ISO_DIR}/boot/grub" "${ISO_DIR}/EFI/BOOT"
    cp -r /usr/lib/grub/x86_64-efi "${ISO_DIR}/boot/grub/" 2>/dev/null || true
fi

# Ensure mandatory .disk metadata exists for Casper and GRUB root discovery
mkdir -p "${ISO_DIR}/.disk"
if [ ! -f "${ISO_DIR}/.disk/info" ]; then
    echo 'Ubuntu 24.04.5 LTS "Noble Numbat" - Release amd64 (PentOS Live Desktop)' > "${ISO_DIR}/.disk/info"
fi
touch "${ISO_DIR}/.disk/base_installable"
[ -f "${ISO_DIR}/.disk/cd_type" ] || echo "full_cd" > "${ISO_DIR}/.disk/cd_type"

# Deploy custom PentOS GRUB menu
mkdir -p "${ISO_DIR}/boot/grub"
if [ -f "${INFRA_DIR}/live/grub/grub.cfg" ]; then
    cp -f "${INFRA_DIR}/live/grub/grub.cfg" "${ISO_DIR}/boot/grub/grub.cfg"
fi

# Ensure kernel & initrd are available in /casper/ from the golden image
mkdir -p "${ISO_DIR}/casper"
LATEST_VMLINUZ=$(sudo find "${MNT_DIR}/boot" -maxdepth 1 -name "vmlinuz-*" | sort -V | tail -n1 || true)
LATEST_INITRD=$(sudo find "${MNT_DIR}/boot" -maxdepth 1 -name "initrd.img-*" | sort -V | tail -n1 || true)
if [ -n "${LATEST_VMLINUZ}" ] && sudo test -f "${LATEST_VMLINUZ}"; then
    echo "==> Deploying golden image kernel (${LATEST_VMLINUZ}) and initrd (${LATEST_INITRD}) to /casper/..."
    sudo cp -Lf "${LATEST_VMLINUZ}" "${ISO_DIR}/casper/vmlinuz"
    sudo cp -Lf "${LATEST_INITRD}" "${ISO_DIR}/casper/initrd"
    sudo chmod 644 "${ISO_DIR}/casper/vmlinuz" "${ISO_DIR}/casper/initrd"
fi

# ------------------------------------------------------------------------------
# 5. Build SquashFS Compressed Rootfs
# ------------------------------------------------------------------------------
echo "==> [5/7] Compressing root filesystem into casper/filesystem.squashfs (XZ)..."

# Generate filesystem manifest and size
sudo chroot "${MNT_DIR}" dpkg-query -W --showformat='${Package} ${Version}\n' > "${ISO_DIR}/casper/filesystem.manifest" 2>/dev/null || true
sudo du -sx --block-size=1 "${MNT_DIR}" | cut -f1 > "${ISO_DIR}/casper/filesystem.size"

# Exclude virtual filesystems, caches, and swap
EXCLUDE_LIST=(
    "proc/*"
    "sys/*"
    "dev/*"
    "tmp/*"
    "run/*"
    "mnt/*"
    "media/*"
    "var/tmp/*"
    "var/cache/apt/archives/*"
    "var/lib/apt/lists/*"
)

sudo mksquashfs "${MNT_DIR}" "${ISO_DIR}/casper/filesystem.squashfs" \
    -comp xz \
    -b 1048576 \
    -Xdict-size 100% \
    -noappend \
    -wildcards \
    -e "${EXCLUDE_LIST[@]}"

# ------------------------------------------------------------------------------
# 6. Unmount Rootfs before ISO packaging
# ------------------------------------------------------------------------------
echo "==> [6/7] Detaching golden image volumes..."
sudo umount -f -l "${MNT_DIR}/boot/efi" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/boot" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/var/log/audit" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/var/log" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/var" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/home" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/tmp" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}" 2>/dev/null || true
sudo vgchange -an vg_pentos 2>/dev/null || true
for dm in $(sudo dmsetup ls 2>/dev/null | grep vg_pentos | awk '{print $1}'); do
    sudo dmsetup remove -f "$dm" 2>/dev/null || true
done
if [ -n "${NBD_DEV}" ]; then
    sudo partx -d "${NBD_DEV}" 2>/dev/null || true
    sudo qemu-nbd --disconnect "${NBD_DEV}" 2>/dev/null || true
fi
NBD_DEV=""

# ------------------------------------------------------------------------------
# 7. Generate Bootable Hybrid ISO with xorriso
# ------------------------------------------------------------------------------
echo "==> [7/7] Generating bootable hybrid ISO via xorriso..."

# Extract or create EFI system partition image
EFI_IMG="${BUILD_DIR}/efi.img"
if [ -f "${BASE_ISO}" ]; then
    7z e -y "${BASE_ISO}" "[BOOT]/2-Boot-NoEmul.img" -o"${BUILD_DIR}" >/dev/null 2>&1 && mv -f "${BUILD_DIR}/2-Boot-NoEmul.img" "${EFI_IMG}" || true
fi

if [ ! -f "${EFI_IMG}" ]; then
    echo "==> Creating fresh EFI FAT partition image..."
    dd if=/dev/zero of="${EFI_IMG}" bs=1M count=8 2>/dev/null
    mkfs.vfat "${EFI_IMG}" >/dev/null
    mkdir -p "${BUILD_DIR}/efi_mnt"
    sudo mount -o loop "${EFI_IMG}" "${BUILD_DIR}/efi_mnt"
    sudo mkdir -p "${BUILD_DIR}/efi_mnt/EFI/BOOT"
    sudo cp -rf "${ISO_DIR}/EFI/BOOT"/* "${BUILD_DIR}/efi_mnt/EFI/BOOT/" 2>/dev/null || true
    sudo umount "${BUILD_DIR}/efi_mnt"
fi

# Ensure early grub.cfg and canonical uppercase paths exist in EFI partition image
mkdir -p "${BUILD_DIR}/efi_mnt"
sudo mount -o loop "${EFI_IMG}" "${BUILD_DIR}/efi_mnt"
sudo mkdir -p "${BUILD_DIR}/efi_mnt/EFI/BOOT"
cat << 'EOF' | sudo tee "${BUILD_DIR}/efi_mnt/EFI/BOOT/grub.cfg" >/dev/null
search --file --set=root /.disk/info
set prefix=($root)/boot/grub
source $prefix/grub.cfg
EOF
sudo umount "${BUILD_DIR}/efi_mnt"

cp -f "${EFI_IMG}" "${ISO_DIR}/boot/grub/efi.img" 2>/dev/null || true

# Extract MBR boot code
BOOT_MBR="${BUILD_DIR}/boot.mbr"
MBR_ARGS=()
if [ -f "${BASE_ISO}" ]; then
    dd if="${BASE_ISO}" bs=512 count=1 of="${BOOT_MBR}" 2>/dev/null || true
    if [ -f "${BOOT_MBR}" ]; then
        MBR_ARGS+=(--grub2-mbr "${BOOT_MBR}")
    fi
fi

# Assemble Universal Hybrid ISO with MBR Type 0xEF + UEFI El Torito
xorriso -as mkisofs \
    -r -V "PENTOS_UBUNTU_LIVE" \
    -o "${OUTPUT_ISO}" \
    -J -l \
    "${MBR_ARGS[@]}" \
    -partition_cyl_align off \
    -partition_offset 16 \
    --mbr-force-bootable \
    -append_partition 2 0xef "${EFI_IMG}" \
    -c '/boot.catalog' \
    -b '/boot/grub/i386-pc/eltorito.img' \
    -no-emul-boot \
    -boot-load-size 4 \
    -boot-info-table \
    --grub2-boot-info \
    -eltorito-alt-boot \
    -e '--interval:appended_partition_2:all::' \
    -no-emul-boot \
    "${ISO_DIR}"

# ------------------------------------------------------------------------------
# Manifest & Checksums
# ------------------------------------------------------------------------------
echo "==> Generating cryptographic checksum and release manifest..."
cd "${COMMON_IMAGES_DIR}"
sha256sum "$(basename "${OUTPUT_ISO}")" > "${CHECKSUM_FILE}"

cat << EOF > "${MANIFEST_FILE}"
{
  "release": "PentOS Ubuntu 24.04 LTS Live Desktop & Installer",
  "version": "${PENTOS_VERSION}",
  "build_date": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "base_os": "Ubuntu 24.04 LTS Desktop (Noble Numbat)",
  "kernel": "6.8.x generic",
  "iso_file": "$(basename "${OUTPUT_ISO}")",
  "format": "hybrid-iso",
  "disk_size": "$(du -h "${OUTPUT_ISO}" | cut -f1)",
  "sha256": "$(awk '{print $1}' "${CHECKSUM_FILE}")",
  "boot_modes": [
    "UEFI 64-bit with Secure Boot support",
    "Legacy BIOS / MBR hybrid"
  ],
  "features": [
    "Casper Live RAM rootfs with OverlayFS",
    "Calamares universal GUI installer wizard",
    "Full PentOS security and penetration testing toolkit",
    "Hardware auto-detection: Wi-Fi, Bluetooth, Intel/AMD GPUs",
    "Direct USB flash drive compatibility (dd of=/dev/sdX)"
  ]
}
EOF

chmod 0644 "${OUTPUT_ISO}" "${CHECKSUM_FILE}" "${MANIFEST_FILE}"

echo "======================================================================"
echo "==> [PentOS Ubuntu 24.04] Live Hybrid ISO Created Successfully!"
echo "==> ISO Image: ${OUTPUT_ISO}"
echo "==> Checksum:  ${CHECKSUM_FILE}"
echo "==> Manifest:  ${MANIFEST_FILE}"
echo "==> Flash to USB: sudo dd if=${OUTPUT_ISO} of=/dev/sdX bs=4M status=progress conv=fsync"
echo "======================================================================"
