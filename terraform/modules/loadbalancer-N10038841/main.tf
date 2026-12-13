resource "azurerm_public_ip" "lb_public_ip" {
  name                = "linux-lb-public-ip"
  location            = var.location
  resource_group_name = var.resource_group_name

  domain_name_label = var.lb_domain_name_label

  allocation_method = "Static"
  sku               = "Standard"

  tags = var.tags
}

# Load balancer
resource "azurerm_lb" "linux_lb" {
  name                = "linux-load-balancer"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                 = "public-frontend"
    public_ip_address_id = azurerm_public_ip.lb_public_ip.id
  }

  tags = var.tags
}

# Backend pool for the three Linux VMs
resource "azurerm_lb_backend_address_pool" "linux_backend_pool" {
  name            = "linux-backend-pool"
  loadbalancer_id = azurerm_lb.linux_lb.id
}

# Associate all three Linux VM network interfaces with the backend pool
resource "azurerm_network_interface_backend_address_pool_association" "linux_backend" {
  count = length(var.linux_nic_ids)

  network_interface_id    = var.linux_nic_ids[count.index]
  ip_configuration_name   = var.linux_ip_conf_names[count.index]
  backend_address_pool_id = azurerm_lb_backend_address_pool.linux_backend_pool.id
}

# Health probe: a VM is alive when HTTP GET / on port 80 returns 200
resource "azurerm_lb_probe" "http_probe" {
  name                = "http-probe"
  loadbalancer_id     = azurerm_lb.linux_lb.id
  protocol            = "Http"
  port                = 80
  request_path        = "/"
  interval_in_seconds = 15
  number_of_probes    = 2
}

# Load-balancing rule: frontend port 80 -> backend pool port 80, using the probe
resource "azurerm_lb_rule" "http_rule" {
  name                           = "http-rule"
  loadbalancer_id                = azurerm_lb.linux_lb.id
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  frontend_ip_configuration_name = azurerm_lb.linux_lb.frontend_ip_configuration[0].name
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.linux_backend_pool.id]
  probe_id                       = azurerm_lb_probe.http_probe.id
}
