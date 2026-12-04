packer {
  required_version = ">= 1.9.0"
  required_plugins {
    qemu = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

variable "iso_path" {
  type        = string
  description = "Path to the target RHEL 10 installation boot ISO"
  default     = "/home/penne/data/pentos/img/rhel-10.3-x86_64-boot.iso"
}

variable "output_dir" {
  type        = string
  description = "Target output directory for baked QCOW2 images"
  default     = "/home/penne/data/pentos/infra/rhel/packer/output"
}

variable "cpus" {
  type        = number
  description = "Number of virtual CPUs for the Packer build VM"
  default     = 4
}

variable "memory" {
  type        = number
  description = "RAM allocated to the Packer build VM in MB"
  default     = 8192
}

variable "disk_size" {
  type        = string
  description = "Virtual disk capacity for the golden image"
  default     = "81920M"
}

variable "ssh_username" {
  type        = string
  description = "Provisioning SSH user configured in kickstart"
  default     = "penne"
}

variable "ssh_password" {
  type        = string
  description = "Provisioning SSH user password"
  default     = "pentest"
}

source "qemu" "centos10_base" {
  iso_url          = var.iso_path
  iso_checksum     = "none"
  output_directory = var.output_dir
  shutdown_command = "echo '${var.ssh_password}' | sudo -S /sbin/poweroff"
  disk_size        = var.disk_size
  format           = "qcow2"
  accelerator      = "kvm"
  http_directory   = "${path.root}/../kickstart"
  ssh_username     = var.ssh_username
  ssh_password     = var.ssh_password
  ssh_timeout      = "45m"
  vm_name          = "pentos-centos10-base.qcow2"
  net_device       = "virtio-net"
  disk_interface   = "virtio"
  cpus             = var.cpus
  memory           = var.memory
  headless         = true

  boot_wait = "5s"
  boot_command = [
    "<up><wait>",
    "e<wait2s>",
    "<down><wait><down><wait><end><wait>",
    " inst.text inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg console=ttyS0,115200n8<wait>",
    "<f10>"
  ]

  qemuargs = [
    ["-cpu", "host"],
    ["-serial", "stdio"]
  ]
}

build {
  sources = ["source.qemu.centos10_base"]

  provisioner "shell" {
    inline = [
      "echo '==> Executing PentOS RHEL 10 base provisioning & Live USB hooks...'",
      "sudo dnf install -y qemu-guest-agent cloud-init cloud-utils-growpart openssh-server openssh-clients linux-firmware gdisk parted dosfstools e2fsprogs dracut-live python3-dnf acl ansible-core openscap-scanner openscap-utils scap-security-guide xml-common unzip audit audispd-plugins chrony rsyslog rsyslog-gnutls aide policycoreutils policycoreutils-python-utils authselect crypto-policies-scripts cronie firewalld postfix s-nail usbguard fapolicyd libreswan gnutls-utils nss-tools pcsc-lite-ccid sequoia-sq libpwquality || true",
      "sudo systemctl enable qemu-guest-agent",
      "sudo systemctl enable cloud-init",
      "sudo systemctl enable sshd",
      "echo '==> Generating generic dracut initramfs with USB/NVMe/live drivers...'",
      "sudo dracut --regenerate-all --force --no-hostonly --add 'dmsquash-live livenet overlayfs usb-storage uas xhci-pci ahci nvme' || sudo dracut --regenerate-all --force --no-hostonly || true",
      "echo '==> Setting up Live Desktop autologin and installer shortcuts...'",
      "sudo mkdir -p /etc/gdm /home/penne/Desktop /etc/skel/Desktop",
      "printf '[daemon]\\nAutomaticLoginEnable=True\\nAutomaticLogin=penne\\nWaylandEnable=true\\n' | sudo tee /etc/gdm/custom.conf",
      "printf '[Desktop Entry]\\nType=Application\\nVersion=1.0\\nName=Install PentOS RHEL 10\\nComment=Permanently install PentOS RHEL 10 security operating system to local disk\\nExec=sudo -E calamares\\nIcon=system-software-install\\nTerminal=false\\nStartupNotify=true\\nCategories=System;Settings;\\nKeywords=installer;system;calamares;pentos;rhel;\\n' | sudo tee /etc/skel/Desktop/pentos-install.desktop",
      "sudo cp -f /etc/skel/Desktop/pentos-install.desktop /home/penne/Desktop/",
      "sudo chmod +x /etc/skel/Desktop/pentos-install.desktop /home/penne/Desktop/pentos-install.desktop",
      "sudo chown -R 1000:1000 /home/penne/Desktop",
      "echo '==> Cleaning machine-id and cloud-init state for golden image generalization...'",
      "sudo truncate -s 0 /etc/machine-id",
      "sudo rm -f /var/lib/dbus/machine-id",
      "sudo cloud-init clean --logs --seed || true"
    ]
  }
}
