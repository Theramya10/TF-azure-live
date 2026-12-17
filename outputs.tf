output "application_gateway_public_ip" {
  description = "Public IP address used by the Application Gateway WAF frontend."
  value       = module.public_ip.public_ip_addresses["appgw"]
}

output "firewall_private_ip" {
  description = "Azure Firewall private IP used by symmetric inspection and spoke egress routes."
  value       = module.firewall.firewall_private_ip_addresses["fw1"]
}

output "vm_private_ip_addresses" {
  description = "Private IP addresses for the frontend and backend VMs."
  value       = module.windows_vm.vm_private_ip_addresses
}
