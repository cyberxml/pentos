#!/usr/bin/env bash
# ==============================================================================
# infra/rhel/scripts/build-live-iso-rhel.sh
# PentOS RHEL 10 Live Desktop & Installer Hybrid ISO Builder
#
# Transforms the hardened, audited pentos-centos10-<VERSION>.qcow2 golden image
# into a bootable, installable hybrid Live ISO (LiveOS SquashFS + Anaconda/Calamares)
# that can be copied directly via dd to a USB flash drive.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
PENTOS_VERSION="$(tr -d '[:space:]' < "${PROJECT_ROOT}/VERSION.txt" 2>/dev/null || echo "v0.1.0")"
INFRA_DIR="${PROJECT_ROOT}/infra/rhel"
COMMON_IMAGES_DIR="${PROJECT_ROOT}/infra/common/images"
BASE_ISO="${PROJECT_ROOT}/img/rhel-10.3-x86_64-boot.iso"

GOLD_QCOW2="${COMMON_IMAGES_DIR}/pentos-centos10-${PENTOS_VERSION}.qcow2"
if [ ! -f "${GOLD_QCOW2}" ]; then
    GOLD_QCOW2="${COMMON_IMAGES_DIR}/pentos-centos10-base.qcow2"
fi

OUTPUT_ISO="${COMMON_IMAGES_DIR}/pentos-centos10-live-${PENTOS_VERSION}.iso"
CHECKSUM_FILE="${COMMON_IMAGES_DIR}/pentos-centos10-live-${PENTOS_VERSION}.iso.sha256"
MANIFEST_FILE="${COMMON_IMAGES_DIR}/pentos-centos10-live-${PENTOS_VERSION}.json"
ISO_LABEL="PENTOS-CENTOS-10-x86_64"

BUILD_DIR=$(mktemp -d /tmp/pentos-centos10-live-build.XXXXXX)
MNT_DIR="${BUILD_DIR}/mnt"
ISO_DIR="${BUILD_DIR}/iso"
ROOTFS_IMG="${BUILD_DIR}/liveos_staging/LiveOS/rootfs.img"
ROOTFS_MNT="${BUILD_DIR}/rootfs_mnt"

NBD_DEV=""

echo "======================================================================"
echo "==> [PentOS CentOS 10] Initiating Live Hybrid ISO Build..."
echo "======================================================================"
echo "==> Source Image: ${GOLD_QCOW2}"
echo "==> Output ISO:   ${OUTPUT_ISO}"
echo "==> Working Dir:  ${BUILD_DIR}"

cleanup() {
    echo -e "\n==> Cleaning up build resources..."
    set +e
    if mountpoint -q "${ROOTFS_MNT}" 2>/dev/null; then
        sudo umount -f -l "${ROOTFS_MNT}" 2>/dev/null || true
    fi
    if [ -d "${MNT_DIR}" ]; then
        for mp in "${MNT_DIR}/dev/pts" "${MNT_DIR}/dev" "${MNT_DIR}/sys" "${MNT_DIR}/proc" \
                  "${MNT_DIR}/boot/efi" "${MNT_DIR}/boot" "${MNT_DIR}/var/log/audit" "${MNT_DIR}/var/log" \
                  "${MNT_DIR}/var/tmp" "${MNT_DIR}/var" "${MNT_DIR}/home" "${MNT_DIR}/tmp" "${MNT_DIR}"; do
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
for tool in qemu-nbd mksquashfs xorriso 7z sha256sum mkfs.ext4 mkfs.vfat; do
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

mkdir -p "${MNT_DIR}" "${ISO_DIR}" "${BUILD_DIR}/liveos_staging/LiveOS" "${ROOTFS_MNT}"

# ------------------------------------------------------------------------------
# 2. Mount Golden QCOW2 Image via Ephemeral CoW Overlay (keeps Golden QCOW2 immutable)
# ------------------------------------------------------------------------------
echo "==> [2/7] Creating CoW overlay and attaching golden image via ${NBD_DEV}..."
LIVE_OVERLAY="${BUILD_DIR}/live-overlay.qcow2"
qemu-img create -f qcow2 -b "${GOLD_QCOW2}" -F qcow2 "${LIVE_OVERLAY}" >/dev/null
sudo qemu-nbd --connect="${NBD_DEV}" "${LIVE_OVERLAY}"
sleep 2
sudo partx -u "${NBD_DEV}" 2>/dev/null || true

sudo vgscan --mknodes >/dev/null 2>&1 || true
sudo vgchange -ay vg_pentos >/dev/null 2>&1 || true

sudo mount /dev/vg_pentos/lv_root "${MNT_DIR}"
sudo mount "${NBD_DEV}p3" "${MNT_DIR}/boot" 2>/dev/null || true
sudo mount "${NBD_DEV}p2" "${MNT_DIR}/boot/efi" 2>/dev/null || sudo mount "${NBD_DEV}p1" "${MNT_DIR}/boot/efi" 2>/dev/null || true
sudo mount /dev/vg_pentos/lv_var "${MNT_DIR}/var" 2>/dev/null || true
sudo mount /dev/vg_pentos/lv_var_tmp "${MNT_DIR}/var/tmp" 2>/dev/null || true
sudo mount /dev/vg_pentos/lv_var_log "${MNT_DIR}/var/log" 2>/dev/null || true
sudo mount /dev/vg_pentos/lv_var_audit "${MNT_DIR}/var/log/audit" 2>/dev/null || true
sudo mount /dev/vg_pentos/lv_home "${MNT_DIR}/home" 2>/dev/null || true
sudo mount /dev/vg_pentos/lv_tmp "${MNT_DIR}/tmp" 2>/dev/null || true

echo "==> Golden rootfs mounted successfully at ${MNT_DIR}."

# ------------------------------------------------------------------------------
# 3. Inject Live OS Desktop Configurations & Calamares Installer
# ------------------------------------------------------------------------------
echo "==> [3/7] Injecting Live Desktop configuration and installer launcher..."

# Install Calamares installer wrapper script
if [ -f "${INFRA_DIR}/live/calamares/pentos-installer" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-installer" "${MNT_DIR}/usr/local/bin/pentos-installer"
    sudo chmod 755 "${MNT_DIR}/usr/local/bin/pentos-installer"
fi

# Install Anaconda Live installer launcher on live desktop, skel, and GNOME app menu
sudo mkdir -p "${MNT_DIR}/home/penne/Desktop" "${MNT_DIR}/etc/skel/Desktop" "${MNT_DIR}/usr/share/applications"
if [ -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" ]; then
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" "${MNT_DIR}/home/penne/Desktop/"
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" "${MNT_DIR}/etc/skel/Desktop/"
    sudo cp -f "${INFRA_DIR}/live/calamares/pentos-install.desktop" "${MNT_DIR}/usr/share/applications/"
    sudo chmod 644 "${MNT_DIR}/usr/share/applications/pentos-install.desktop"
    sudo chmod +x "${MNT_DIR}/home/penne/Desktop/pentos-install.desktop" "${MNT_DIR}/etc/skel/Desktop/pentos-install.desktop"
    sudo chown -R 1000:1000 "${MNT_DIR}/home/penne/Desktop"
fi

# Ensure GNOME Desktop (Workstation), GDM, Anaconda GUI installer, dbus-daemon, desktop icons, and CentOS-signed UEFI Shim/GRUB are installed
if ! sudo chroot "${MNT_DIR}" rpm -q gdm gnome-shell shim-x64 grub2-efi-x64 anaconda anaconda-gui gnome-shell-extension-desktop-icons dbus-daemon >/dev/null 2>&1; then
    echo "==> Installing GNOME Desktop (Workstation), Anaconda GUI installer, dbus-daemon, desktop icons, and CentOS UEFI Shim/GRUB..."
    sudo mount --bind /proc "${MNT_DIR}/proc"
    sudo mount --bind /sys "${MNT_DIR}/sys"
    sudo mount --bind /dev "${MNT_DIR}/dev"
    sudo mount --bind /dev/pts "${MNT_DIR}/dev/pts"

    RESOLV_BACKUP=""
    if sudo test -L "${MNT_DIR}/etc/resolv.conf" || sudo test -f "${MNT_DIR}/etc/resolv.conf"; then
        RESOLV_BACKUP="${BUILD_DIR}/resolv.conf.bak"
        sudo cp -a "${MNT_DIR}/etc/resolv.conf" "${RESOLV_BACKUP}"
    fi
    sudo rm -f "${MNT_DIR}/etc/resolv.conf"
    sudo cp -Lf /etc/resolv.conf "${MNT_DIR}/etc/resolv.conf"

    if ! sudo chroot "${MNT_DIR}" rpm -q gdm gnome-shell >/dev/null 2>&1; then
        sudo chroot "${MNT_DIR}" dnf group install -y "Workstation" --nobest || \
            sudo chroot "${MNT_DIR}" dnf install -y gdm gnome-shell gnome-session nautilus firefox xorg-x11-server-Xwayland NetworkManager-wifi linux-firmware
    fi
    sudo chroot "${MNT_DIR}" dnf install -y \
        anaconda anaconda-gui anaconda-tui anaconda-install-env-deps \
        gnome-shell-extension-desktop-icons dbus-daemon \
        xhost shim-x64 grub2-efi-x64 grub2-efi-x64-modules efibootmgr || true
    sudo chroot "${MNT_DIR}" dnf clean all

    if [ -n "${RESOLV_BACKUP}" ] && [ -e "${RESOLV_BACKUP}" ]; then
        sudo rm -f "${MNT_DIR}/etc/resolv.conf"
        sudo cp -a "${RESOLV_BACKUP}" "${MNT_DIR}/etc/resolv.conf"
    fi

    for mp in "${MNT_DIR}/dev/pts" "${MNT_DIR}/dev" "${MNT_DIR}/sys" "${MNT_DIR}/proc"; do
        sudo umount -f -l "${mp}" 2>/dev/null || true
    done
fi

# Always ensure graphical.target, GDM, and NetworkManager are enabled
echo "==> Enabling graphical.target, GDM, and NetworkManager..."
sudo chroot "${MNT_DIR}" systemctl set-default graphical.target
sudo chroot "${MNT_DIR}" systemctl enable gdm
sudo chroot "${MNT_DIR}" systemctl enable NetworkManager || true

# Configure GDM autologin for penne and skip gnome-initial-setup wizard
sudo mkdir -p "${MNT_DIR}/etc/gdm" "${MNT_DIR}/home/penne/.config" "${MNT_DIR}/etc/skel/.config"
cat << 'EOF' | sudo tee "${MNT_DIR}/etc/gdm/custom.conf" >/dev/null
[daemon]
AutomaticLoginEnable=True
AutomaticLogin=penne
WaylandEnable=true
EOF
echo "yes" | sudo tee "${MNT_DIR}/home/penne/.config/gnome-initial-setup-done" "${MNT_DIR}/etc/skel/.config/gnome-initial-setup-done" >/dev/null
sudo chown -R 1000:1000 "${MNT_DIR}/home/penne/.config"

# Grant passwordless sudo to user penne in the live environment
# Prefix with zz- so it sorts AFTER /etc/sudoers.d/wheel-nopasswd (last matching rule wins in sudoers)
sudo mkdir -p "${MNT_DIR}/etc/sudoers.d"
sudo rm -f "${MNT_DIR}/etc/sudoers.d/99-penne-live"
echo "penne ALL=(ALL) NOPASSWD:ALL" | sudo tee "${MNT_DIR}/etc/sudoers.d/zz-99-penne-live" >/dev/null
sudo chmod 0440 "${MNT_DIR}/etc/sudoers.d/zz-99-penne-live"

# Enable Desktop Icons extension & pin Install PentOS button in GNOME Dash (Live USB only)
sudo mkdir -p "${MNT_DIR}/etc/dconf/profile" "${MNT_DIR}/etc/dconf/db/local.d"
cat << 'EOF' | sudo tee "${MNT_DIR}/etc/dconf/profile/user" >/dev/null
user-db:user
system-db:local
EOF
cat << 'EOF' | sudo tee "${MNT_DIR}/etc/dconf/db/local.d/00-pentos-live" >/dev/null
[org/gnome/shell]
enabled-extensions=['desktop-icons@gnome-shell-extensions.gcampax.github.com']
favorite-apps=['pentos-install.desktop', 'org.gnome.Ptyxis.desktop', 'org.mozilla.firefox.desktop', 'org.gnome.Nautilus.desktop']
EOF
sudo chroot "${MNT_DIR}" dconf update 2>/dev/null || true

# Auto-remove Live USB installer buttons, dash pin, and live autologin on installed SSD first boot
sudo mkdir -p "${MNT_DIR}/usr/local/sbin" "${MNT_DIR}/etc/systemd/system"
cat << 'EOF' | sudo tee "${MNT_DIR}/usr/local/sbin/pentos-cleanup-installed.sh" >/dev/null
#!/usr/bin/env bash
set -e
rm -f /home/penne/Desktop/pentos-install.desktop
rm -f /etc/skel/Desktop/pentos-install.desktop
rm -f /usr/share/applications/pentos-install.desktop
rm -f /usr/local/bin/pentos-installer
rm -f /etc/sudoers.d/99-penne-live /etc/sudoers.d/zz-99-penne-live
rm -f /etc/dconf/db/local.d/00-pentos-live
dconf update 2>/dev/null || true
if [ -f /etc/gdm/custom.conf ]; then
    sed -i '/^AutomaticLogin/d' /etc/gdm/custom.conf
fi
# Force password change for pre-installed 'penne' account on first login
if id penne >/dev/null 2>&1; then
    chage -d 0 penne || true
fi
rm -f /etc/systemd/system/multi-user.target.wants/pentos-cleanup-installed.service
rm -f /etc/systemd/system/pentos-cleanup-installed.service
rm -f /usr/local/sbin/pentos-cleanup-installed.sh
EOF
sudo chmod 755 "${MNT_DIR}/usr/local/sbin/pentos-cleanup-installed.sh"

cat << 'EOF' | sudo tee "${MNT_DIR}/etc/systemd/system/pentos-cleanup-installed.service" >/dev/null
[Unit]
Description=Remove PentOS Live USB installer artifacts on installed system
ConditionKernelCommandLine=!rd.live.image
Before=gdm.service display-manager.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/pentos-cleanup-installed.sh

[Install]
WantedBy=multi-user.target
EOF
sudo chroot "${MNT_DIR}" systemctl enable pentos-cleanup-installed.service 2>/dev/null || true

# Clean ephemeral machine-id and temp logs
sudo truncate -s 0 "${MNT_DIR}/etc/machine-id"
sudo rm -rf "${MNT_DIR}/var/log/journal"/* 2>/dev/null || true
sudo rm -rf "${MNT_DIR}/tmp"/* "${MNT_DIR}/var/tmp"/* 2>/dev/null || true

# Relabel SELinux file contexts offline (critical when modifying rootfs from an Ubuntu/AppArmor host)
if sudo test -x "${MNT_DIR}/usr/sbin/setfiles" && sudo test -f "${MNT_DIR}/etc/selinux/targeted/contexts/files/file_contexts"; then
    echo "==> Relabeling SELinux file contexts across golden image via setfiles..."
    sudo chroot "${MNT_DIR}" /usr/sbin/setfiles -F -e /proc -e /sys -e /dev -e /boot/efi \
        /etc/selinux/targeted/contexts/files/file_contexts / || true
fi

# ------------------------------------------------------------------------------
# 4. Extract Signed Bootloader & Kernel from Base Boot ISO
# ------------------------------------------------------------------------------
echo "==> [4/7] Extracting EFI, PXEboot, and ISOLINUX from base RHEL ISO..."
if [ -f "${BASE_ISO}" ]; then
    7z x -y "${BASE_ISO}" \
        "EFI/*" \
        "boot/*" \
        "images/pxeboot/*" \
        "images/eltorito.img" \
        "isolinux/*" \
        "-o${ISO_DIR}" >/dev/null
else
    echo "==> Base ISO not found; generating fallback boot structure..."
    mkdir -p "${ISO_DIR}/EFI/BOOT" "${ISO_DIR}/boot/grub2" "${ISO_DIR}/images/pxeboot" "${ISO_DIR}/isolinux"
fi

# Deploy customized PentOS GRUB and ISOLINUX configs (both EFI/BOOT and boot/grub2 for UEFI & Legacy BIOS)
mkdir -p "${ISO_DIR}/EFI/BOOT" "${ISO_DIR}/EFI/centos" "${ISO_DIR}/boot/grub2" "${ISO_DIR}/isolinux"
if [ -f "${INFRA_DIR}/live/grub/grub.cfg" ]; then
    cp -f "${INFRA_DIR}/live/grub/grub.cfg" "${ISO_DIR}/EFI/BOOT/grub.cfg"
    cp -f "${INFRA_DIR}/live/grub/grub.cfg" "${ISO_DIR}/EFI/centos/grub.cfg"
    cp -f "${INFRA_DIR}/live/grub/grub.cfg" "${ISO_DIR}/boot/grub2/grub.cfg"
fi
if [ -f "${INFRA_DIR}/live/isolinux/isolinux.cfg" ]; then
    cp -f "${INFRA_DIR}/live/isolinux/isolinux.cfg" "${ISO_DIR}/isolinux/isolinux.cfg"
fi

# Align UEFI Shim & GRUB with golden image's CentOS Stream 10 signing key (fixes Secure Boot)
for efi_src in "${MNT_DIR}/boot/efi/EFI/centos" "${MNT_DIR}/boot/efi/EFI/BOOT"; do
    if sudo test -f "${efi_src}/shimx64.efi"; then
        echo "==> Deploying CentOS-signed shimx64.efi -> EFI/BOOT/BOOTX64.EFI from ${efi_src}..."
        sudo cp -f "${efi_src}/shimx64.efi" "${ISO_DIR}/EFI/BOOT/BOOTX64.EFI"
        sudo chmod 644 "${ISO_DIR}/EFI/BOOT/BOOTX64.EFI"
        break
    elif sudo test -f "${efi_src}/BOOTX64.EFI"; then
        sudo cp -f "${efi_src}/BOOTX64.EFI" "${ISO_DIR}/EFI/BOOT/BOOTX64.EFI"
        sudo chmod 644 "${ISO_DIR}/EFI/BOOT/BOOTX64.EFI"
        break
    fi
done
for efi_src in "${MNT_DIR}/boot/efi/EFI/centos" "${MNT_DIR}/boot/efi/EFI/BOOT"; do
    if sudo test -f "${efi_src}/grubx64.efi"; then
        echo "==> Deploying CentOS-signed grubx64.efi from ${efi_src}..."
        sudo cp -f "${efi_src}/grubx64.efi" "${ISO_DIR}/EFI/BOOT/grubx64.efi"
        sudo chmod 644 "${ISO_DIR}/EFI/BOOT/grubx64.efi"
        break
    fi
done
for efi_src in "${MNT_DIR}/boot/efi/EFI/centos" "${MNT_DIR}/boot/efi/EFI/BOOT"; do
    if sudo test -f "${efi_src}/mmx64.efi"; then
        sudo cp -f "${efi_src}/mmx64.efi" "${ISO_DIR}/EFI/BOOT/mmx64.efi"
        sudo chmod 644 "${ISO_DIR}/EFI/BOOT/mmx64.efi"
        break
    fi
done

# Deploy dmsquash-live module to dracut inside golden rootfs
if [ -d "${INFRA_DIR}/live/dracut/90dmsquash-live" ]; then
    echo "==> Injecting dmsquash-live module into dracut..."
    sudo mkdir -p "${MNT_DIR}/usr/lib/dracut/modules.d/90dmsquash-live"
    sudo cp -rf "${INFRA_DIR}/live/dracut/90dmsquash-live"/* "${MNT_DIR}/usr/lib/dracut/modules.d/90dmsquash-live/"
    sudo chmod +x "${MNT_DIR}/usr/lib/dracut/modules.d/90dmsquash-live/"*
fi

# Locate kernel and generate live-capable initramfs via Dracut
LATEST_VMLINUZ=$(sudo find "${MNT_DIR}/boot" -maxdepth 1 -name "vmlinuz-*" ! -name "*rescue*" | sort -V | tail -n1 || true)
KVER=$(sudo ls "${MNT_DIR}/usr/lib/modules" 2>/dev/null | sort -V | tail -n1 || true)

if [ -n "${KVER}" ] && sudo test -d "${MNT_DIR}/usr/lib/modules/${KVER}"; then
    echo "==> Building live-capable initramfs for kernel ${KVER} via Dracut (dmsquash-live)..."
    sudo mount --bind /proc "${MNT_DIR}/proc"
    sudo mount --bind /sys "${MNT_DIR}/sys"
    sudo mount --bind /dev "${MNT_DIR}/dev"
    sudo mount --bind /dev/pts "${MNT_DIR}/dev/pts"

    sudo chroot "${MNT_DIR}" dracut --no-hostonly --add "dmsquash-live" --omit-drivers "cnic bnx2i" --force "/boot/initramfs-live-${KVER}.img" "${KVER}"

    sudo umount "${MNT_DIR}/dev/pts" 2>/dev/null || true
    sudo umount "${MNT_DIR}/dev" 2>/dev/null || true
    sudo umount "${MNT_DIR}/sys" 2>/dev/null || true
    sudo umount "${MNT_DIR}/proc" 2>/dev/null || true

    LIVE_INITRD="${MNT_DIR}/boot/initramfs-live-${KVER}.img"
else
    LIVE_INITRD=$(sudo find "${MNT_DIR}/boot" -maxdepth 1 -name "initramfs-*.img" ! -name "*kdump*" ! -name "*rescue*" | sort -V | tail -n1 || true)
fi

if [ -n "${LATEST_VMLINUZ}" ] && sudo test -f "${LATEST_VMLINUZ}"; then
    echo "==> Deploying golden image kernel (${LATEST_VMLINUZ}) and live initramfs (${LIVE_INITRD})..."
    sudo cp -Lf "${LATEST_VMLINUZ}" "${ISO_DIR}/images/pxeboot/vmlinuz"
    sudo cp -Lf "${LIVE_INITRD}" "${ISO_DIR}/images/pxeboot/initrd.img"
    sudo chmod 644 "${ISO_DIR}/images/pxeboot/vmlinuz" "${ISO_DIR}/images/pxeboot/initrd.img"
fi

# Synchronize isolinux kernel
cp -f "${ISO_DIR}/images/pxeboot/vmlinuz" "${ISO_DIR}/isolinux/vmlinuz" 2>/dev/null || true
cp -f "${ISO_DIR}/images/pxeboot/initrd.img" "${ISO_DIR}/isolinux/initrd.img" 2>/dev/null || true

# ------------------------------------------------------------------------------
# 5. Build RHEL LiveOS Filesystem (ext4 rootfs.img inside squashfs.img)
# ------------------------------------------------------------------------------
echo "==> [5/7] Creating LiveOS rootfs.img and compressing into LiveOS/squashfs.img..."

# Calculate used size of mounted rootfs and allocate sparse ext4 image (+4GB buffer)
USED_MB=$(sudo du -sm "${MNT_DIR}" | awk '{print $1}')
ROOTFS_MB=$(( USED_MB + 4096 ))

echo "==> Allocating ${ROOTFS_MB} MB ext4 container for LiveOS rootfs..."
truncate -s "${ROOTFS_MB}M" "${ROOTFS_IMG}"
mkfs.ext4 -F -L "PentOS-Root" -O ^has_journal "${ROOTFS_IMG}" >/dev/null

sudo mount -o loop "${ROOTFS_IMG}" "${ROOTFS_MNT}"

echo "==> Syncing golden OS files into LiveOS rootfs container..."
sudo rsync -aHAX --delete \
    --exclude="/proc/*" \
    --exclude="/sys/*" \
    --exclude="/dev/*" \
    --exclude="/tmp/*" \
    --exclude="/run/*" \
    --exclude="/mnt/*" \
    --exclude="/media/*" \
    --exclude="/var/tmp/*" \
    --exclude="/var/cache/dnf/*" \
    "${MNT_DIR}/" "${ROOTFS_MNT}/"

# Configure Live fstab and machine-id
echo "# PentOS LiveOS fstab" | sudo tee "${ROOTFS_MNT}/etc/fstab" >/dev/null
sudo truncate -s 0 "${ROOTFS_MNT}/etc/machine-id"

# Ensure SELinux contexts on LiveOS rootfs.img (including newly written fstab/machine-id)
if sudo test -x "${ROOTFS_MNT}/usr/sbin/setfiles" && sudo test -f "${ROOTFS_MNT}/etc/selinux/targeted/contexts/files/file_contexts"; then
    echo "==> Applying SELinux labels to LiveOS rootfs.img..."
    sudo chroot "${ROOTFS_MNT}" /usr/sbin/setfiles -F -e /proc -e /sys -e /dev \
        /etc/selinux/targeted/contexts/files/file_contexts /etc/fstab /etc/machine-id /etc/ld.so.cache || true
fi

sudo umount "${ROOTFS_MNT}"

# Compress rootfs.img into LiveOS/squashfs.img
mkdir -p "${ISO_DIR}/LiveOS"
sudo mksquashfs "${BUILD_DIR}/liveos_staging" "${ISO_DIR}/LiveOS/squashfs.img" \
    -comp xz \
    -b 1048576 \
    -Xdict-size 100% \
    -noappend

# ------------------------------------------------------------------------------
# 6. Unmount Rootfs before ISO packaging
# ------------------------------------------------------------------------------
echo "==> [6/7] Detaching golden image volumes..."
sudo umount -f -l "${MNT_DIR}/boot/efi" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/boot" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/var/log/audit" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/var/log" 2>/dev/null || true
sudo umount -f -l "${MNT_DIR}/var/tmp" 2>/dev/null || true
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

EFI_IMG="${BUILD_DIR}/efi.img"
if [ -f "${BASE_ISO}" ]; then
    7z e -y "${BASE_ISO}" "[BOOT]/2-Boot-NoEmul.img" -o"${BUILD_DIR}" >/dev/null 2>&1 && mv -f "${BUILD_DIR}/2-Boot-NoEmul.img" "${EFI_IMG}" || true
fi

if [ ! -f "${EFI_IMG}" ]; then
    echo "==> Creating fresh EFI FAT partition image..."
    dd if=/dev/zero of="${EFI_IMG}" bs=1M count=16 2>/dev/null
    mkfs.vfat "${EFI_IMG}" >/dev/null
    mkdir -p "${BUILD_DIR}/efi_mnt"
    sudo mount -o loop "${EFI_IMG}" "${BUILD_DIR}/efi_mnt"
    sudo mkdir -p "${BUILD_DIR}/efi_mnt/EFI/BOOT"
    sudo cp -rf "${ISO_DIR}/EFI/BOOT"/* "${BUILD_DIR}/efi_mnt/EFI/BOOT/" 2>/dev/null || true
    sudo umount "${BUILD_DIR}/efi_mnt"
fi

# Ensure CentOS-signed shim/GRUB and early grub.cfg exist in EFI partition image
# Place stub grub.cfg in BOTH /EFI/BOOT and /EFI/centos (CentOS grubx64.efi embedded prefix)
mkdir -p "${BUILD_DIR}/efi_mnt"
sudo mount -o loop "${EFI_IMG}" "${BUILD_DIR}/efi_mnt"
sudo mkdir -p "${BUILD_DIR}/efi_mnt/EFI/BOOT" "${BUILD_DIR}/efi_mnt/EFI/centos"
for efi_bin in BOOTX64.EFI grubx64.efi mmx64.efi; do
    if [ -f "${ISO_DIR}/EFI/BOOT/${efi_bin}" ]; then
        sudo cp -f "${ISO_DIR}/EFI/BOOT/${efi_bin}" "${BUILD_DIR}/efi_mnt/EFI/BOOT/${efi_bin}"
    fi
done
cat << EOF | sudo tee "${BUILD_DIR}/efi_mnt/EFI/BOOT/grub.cfg" "${BUILD_DIR}/efi_mnt/EFI/centos/grub.cfg" >/dev/null
search --no-floppy --set=root -l '${ISO_LABEL}'
set prefix=(\$root)/EFI/BOOT
configfile \$prefix/grub.cfg
EOF
sudo umount "${BUILD_DIR}/efi_mnt"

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
    -r -V "${ISO_LABEL}" \
    -o "${OUTPUT_ISO}" \
    -J -l \
    "${MBR_ARGS[@]}" \
    -partition_cyl_align off \
    -partition_offset 16 \
    -partition_hd_cyl 64 \
    -partition_sec_hd 32 \
    --mbr-force-bootable \
    -append_partition 2 0xef "${EFI_IMG}" \
    -b '/images/eltorito.img' \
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
  "release": "PentOS CentOS 10 Live GNOME Desktop",
  "version": "${PENTOS_VERSION}",
  "build_date": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "base_os": "CentOS Stream 10 (RHEL 10 Compatible)",
  "kernel": "6.12.x x86_64",
  "iso_file": "$(basename "${OUTPUT_ISO}")",
  "format": "hybrid-iso",
  "disk_size": "$(du -h "${OUTPUT_ISO}" | cut -f1)",
  "sha256": "$(awk '{print $1}' "${CHECKSUM_FILE}")",
  "boot_modes": [
    "UEFI 64-bit with Secure Boot support",
    "Legacy BIOS / MBR hybrid"
  ],
  "features": [
    "GNOME Workstation Live Desktop with GDM autologin",
    "Dracut dmsquash-live RAM rootfs with OverlayFS",
    "Full PentOS security and penetration testing toolkit",
    "Declarative PAM, modern auditd, and crypto-policies baseline",
    "Direct USB flash drive compatibility (dd of=/dev/sdX)"
  ]
}
EOF

chmod 0644 "${OUTPUT_ISO}" "${CHECKSUM_FILE}" "${MANIFEST_FILE}"

echo "======================================================================"
echo "==> [PentOS CentOS 10] Live Hybrid ISO Created Successfully!"
echo "==> ISO Image: ${OUTPUT_ISO}"
echo "==> Checksum:  ${CHECKSUM_FILE}"
echo "==> Manifest:  ${MANIFEST_FILE}"
echo "==> Flash to USB: sudo dd if=${OUTPUT_ISO} of=/dev/sdX bs=4M status=progress conv=fsync"
echo "======================================================================"
