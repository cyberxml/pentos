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
  description = "Path to the target Ubuntu 24.04 LTS installation boot ISO"
  default     = "/home/penne/data/pentos/img/ubuntu-24.04.5.1-desktop-amd64.iso"
}

variable "output_dir" {
  type        = string
  description = "Target output directory for baked QCOW2 images"
  default     = "/home/penne/data/pentos/infra/ubuntu/packer/output"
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
  description = "Provisioning SSH user configured in autoinstall"
  default     = "penne"
}

variable "ssh_password" {
  type        = string
  description = "Provisioning SSH user password"
  default     = "pentest"
}

source "qemu" "ubuntu2404_base" {
  iso_url          = var.iso_path
  iso_checksum     = "none"
  output_directory = var.output_dir
  shutdown_command = "echo '${var.ssh_password}' | sudo -S /sbin/poweroff"
  disk_size        = var.disk_size
  format           = "qcow2"
  accelerator      = "kvm"
  http_directory   = "${path.root}/../autoinstall"
  ssh_username     = var.ssh_username
  ssh_password     = var.ssh_password
  ssh_timeout      = "45m"
  vm_name          = "pentos-ubuntu2404-base.qcow2"
  net_device       = "virtio-net"
  disk_interface   = "virtio"
  cpus             = var.cpus
  memory           = var.memory
  headless         = true

  boot_wait = "5s"
  boot_command = [
    "c<wait>",
    "linux /casper/vmlinuz autoinstall ds=\"nocloud-net;s=http://{{ .HTTPIP }}:{{ .HTTPPort }}/\" console=tty0 console=ttyS0,115200n8 ---<enter><wait>",
    "initrd /casper/initrd<enter><wait>",
    "boot<enter>"
  ]

  qemuargs = [
    ["-cpu", "host"],
    ["-serial", "file:serial-console.log"]
  ]
}

build {
  sources = ["source.qemu.ubuntu2404_base"]

  provisioner "shell" {
    inline = [
      "echo '==> Executing PentOS Ubuntu 24.04 LTS base provisioning & Live USB hooks...'",
      "export DEBIAN_FRONTEND=noninteractive",
      "sudo apt-get update -y",
      "sudo apt-get install -y --no-install-recommends qemu-guest-agent cloud-init cloud-guest-utils openssh-server linux-firmware gparted dosfstools e2fsprogs parted grub-pc grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed efibootmgr",
      "sudo apt-get install -y --no-install-recommends casper calamares calamares-settings-ubuntu-common || true",
      "sudo systemctl enable qemu-guest-agent || true",
      "sudo systemctl enable cloud-init || true",
      "sudo systemctl enable ssh || true",
      "echo '==> Configuring generic initramfs policy with USB and NVMe storage drivers...'",
      "echo 'MODULES=most' | sudo tee /etc/initramfs-tools/conf.d/driver-policy",
      "sudo update-initramfs -u -k all || true",
      "echo '==> Setting up Live Desktop autologin and installer shortcuts...'",
      "sudo mkdir -p /etc/gdm3 /home/penne/Desktop /etc/skel/Desktop",
      "printf '[daemon]\\nAutomaticLoginEnable=true\\nAutomaticLogin=penne\\nWaylandEnable=true\\n' | sudo tee /etc/gdm3/custom.conf",
      "printf '[Desktop Entry]\\nType=Application\\nVersion=1.0\\nName=Install PentOS Linux\\nComment=Permanently install PentOS security operating system to hard disk or SSD\\nExec=sudo -E calamares\\nIcon=system-software-install\\nTerminal=false\\nStartupNotify=true\\nCategories=System;Settings;\\nKeywords=installer;system;calamares;pentos;\\n' | sudo tee /etc/skel/Desktop/pentos-install.desktop",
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
