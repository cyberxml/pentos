variable "libvirt_uri" {
  type        = string
  description = "Connection URI for local libvirt daemon"
  default     = "qemu:///system"
}

variable "pool_name" {
  type        = string
  description = "Name of the libvirt storage pool inside the PentOS project directory"
  default     = "pentos"
}

variable "base_volume_name" {
  type        = string
  description = "Name of the base golden volume inside the pool"
  default     = "pentos-ubuntu2404-base.qcow2"
}

variable "base_image_path" {
  type        = string
  description = "Path to the base golden QCOW2 image baked by Packer"
  default     = "/home/penne/data/pentos/infra/common/images/pentos-ubuntu2404-base.qcow2"
}

variable "vm_name" {
  type        = string
  description = "Name of the ephemeral verification domain"
  default     = "pentos-ubuntu2404-test-instance"
}

variable "vm_memory" {
  type        = string
  description = "Memory allocated to the test VM in MB"
  default     = "8192"
}

variable "vm_vcpu" {
  type        = number
  description = "Virtual CPUs allocated to the test VM"
  default     = 4
}

variable "disk_size" {
  type        = number
  description = "Capacity of ephemeral COW disk in bytes (default 80GB)"
  default     = 85899345920 # 80 GB
}

variable "network_name" {
  type        = string
  description = "Libvirt virtual network name"
  default     = "default"
}
