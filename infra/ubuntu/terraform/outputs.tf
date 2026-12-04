output "vm_id" {
  description = "Unique identifier of the ephemeral Ubuntu verification domain"
  value       = libvirt_domain.pentos_ubuntu_test_vm.id
}

output "vm_ip_address" {
  description = "DHCP IP address leased to the ephemeral Ubuntu verification domain"
  value       = try(libvirt_domain.pentos_ubuntu_test_vm.network_interface[0].addresses[0], "unknown")
}
