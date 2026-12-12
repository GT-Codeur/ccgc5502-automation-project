output "load_balancer_name" {
  value = azurerm_lb.linux_lb.name
}

output "lb_fqdn" {
  description = "FQDN of the load balancer public IP"
  value       = azurerm_public_ip.lb_public_ip.fqdn
}