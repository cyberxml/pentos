#!/usr/bin/bash

# check if module should be included
check() {
    return 255
}

# module dependencies
depends() {
    echo dm
    return 0
}

# kernel modules needed for live booting
installkernel() {
    hostonly="" instmods squashfs loop iso9660 overlay dm_snapshot dm_thin_pool cdrom sr_mod uas usb_storage
}

# install binaries, hooks, generators and helper scripts
install() {
    inst_multiple -o \
        dd \
        blkid \
        dmsetup \
        losetup \
        mount \
        umount \
        udevadm \
        blockdev

    inst_simple "$moddir/dracut-dmsquash-generator" "$systemdutildir/system-generators/dracut-dmsquash-generator"
    inst_simple "$moddir/dmsquash-live-root" "/sbin/dmsquash-live-root"
    inst_simple "$moddir/img-lib.sh" "/lib/img-lib.sh"
    inst_simple "$moddir/img-lib.sh" "/usr/lib/img-lib.sh"
    inst_hook cmdline 30 "$moddir/parse-dmsquash-live.sh"
    inst_hook pre-udev 30 "$moddir/dmsquash-live-genrules.sh"
    inst_hook pre-udev 30 "$moddir/dmsquash-liveiso-genrules.sh"
}
