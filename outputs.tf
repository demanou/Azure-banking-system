output "resource_group_name" {
  value = azurerm_resource_group.rg.name
}

output "virtual_network_id" {
  value = azurerm_virtual_network.vnet.id
}

output "app_url" {
  description = "Web tier through the public front-end load balancer."
  value       = "http://${azurerm_public_ip.frontend_lb.ip_address}"
}

output "app_api_url" {
  description = "Web tier -> business tier test (/api/ proxied to the backend load balancer)."
  value       = "http://${azurerm_public_ip.frontend_lb.ip_address}/api/"
}

output "bastion_public_ip" {
  value = azurerm_public_ip.bastion.ip_address
}

output "azure_firewall_private_ip" {
  value = azurerm_firewall.main.ip_configuration[0].private_ip_address
}

output "business_load_balancer_private_ip" {
  value = azurerm_lb.business.frontend_ip_configuration[0].private_ip_address
}

output "sql_listener" {
  description = "SQL endpoint for the apps (data load balancer / Always On listener)."
  value       = "${azurerm_private_dns_a_record.sql_listener.name}.${azurerm_private_dns_zone.internal.name} (${local.sql_lb_ip})"
}

output "sql_vm_private_ips" {
  value = { for k, nic in azurerm_network_interface.sql : k => nic.private_ip_address }
}

output "sql_vm_admin_password" {
  description = "Windows admin password of the SQL VMs. Read with: terraform output -raw sql_vm_admin_password"
  value       = random_password.vm_admin.result
  sensitive   = true
}

output "sql_login_password" {
  description = "Password of the SQL login (var.sql_admin_login). Read with: terraform output -raw sql_login_password"
  value       = random_password.sql_login.result
  sensitive   = true
}
