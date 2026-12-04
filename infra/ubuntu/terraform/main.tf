terraform {
  required_version = ">= 1.5.0"
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.7.6"
    }
  }
}

provider "libvirt" {
  uri = var.libvirt_uri
}

# Ephemeral Copy-on-Write (COW) Test Volume based on Ubuntu 24.04 golden base
resource "libvirt_volume" "ubuntu_test_vm_disk" {
  name             = "pentos-ubuntu-test-vm.qcow2"
  pool             = var.pool_name
  base_volume_name = var.base_volume_name
  base_volume_pool = var.pool_name
  size             = var.disk_size
  format           = "qcow2"
}

# Cloud-Init Disk
resource "libvirt_cloudinit_disk" "ubuntu_commoninit" {
  name      = "ubuntu-commoninit.iso"
  pool      = var.pool_name
  user_data = templatefile("${path.module}/cloud-init.cfg", {
    ssh_public_key = trimspace(file("${path.module}/../../../keys/pentos.pub"))
  })
}

# Ephemeral Test VM Definition for Ubuntu 24.04 LTS
resource "libvirt_domain" "pentos_ubuntu_test_vm" {
  name     = var.vm_name
  memory   = var.vm_memory
  vcpu     = var.vm_vcpu

  cpu {
    mode = "host-passthrough"
  }

  cloudinit = libvirt_cloudinit_disk.ubuntu_commoninit.id

  network_interface {
    network_name   = var.network_name
    wait_for_lease = true
  }

  disk {
    volume_id = libvirt_volume.ubuntu_test_vm_disk.id
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
}
