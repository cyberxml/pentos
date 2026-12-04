output "vm_id" {
  value       = libvirt_domain.pentos_test_vm.id
  description = "Unique identifier of the ephemeral test domain"
}

output "vm_name" {
  value       = libvirt_domain.pentos_test_vm.name
  description = "Domain name of the ephemeral test instance"
}

output "vm_ip_address" {
  value       = try(libvirt_domain.pentos_test_vm.network_interface[0].addresses[0], "unknown")
  description = "Assigned IP address of the ephemeral PentOS test instance"
}
