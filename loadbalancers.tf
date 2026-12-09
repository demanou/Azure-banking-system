locals {
  business_lb_ip = cidrhost(var.subnet_prefixes.business, 10) # 10.20.3.10 with the default CIDRs
  sql_lb_ip      = cidrhost(var.subnet_prefixes.data, 10)     # 10.20.4.10 = Always On listener IP
}

# ---------------- Front-end load balancer (public) -> Web VM Scale Set ----------------
resource "azurerm_public_ip" "frontend_lb" {
  name                = "${local.name}-pip-frontend-lb"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_lb" "frontend" {
  name                = "${local.name}-lb-frontend"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                 = "public-frontend"
    public_ip_address_id = azurerm_public_ip.frontend_lb.id
  }
  tags = var.tags
}

resource "azurerm_lb_backend_address_pool" "web" {
  name            = "web-backend-pool"
  loadbalancer_id = azurerm_lb.frontend.id
}

resource "azurerm_lb_probe" "web" {
  name            = "web-http-probe"
  loadbalancer_id = azurerm_lb.frontend.id
  protocol        = "Http"
  port            = 80
  request_path    = "/"
}

# The rule also gives the web VMs outbound Internet access (default outbound SNAT).
resource "azurerm_lb_rule" "web_http" {
  name                           = "web-http"
  loadbalancer_id                = azurerm_lb.frontend.id
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  frontend_ip_configuration_name = "public-frontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.web.id]
  probe_id                       = azurerm_lb_probe.web.id
}

# ---------------- Backend load balancer (internal) -> Business VM Scale Set ----------------
resource "azurerm_lb" "business" {
  name                = "${local.name}-lb-business"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = "business-private-frontend"
    subnet_id                     = azurerm_subnet.business.id
    private_ip_address            = local.business_lb_ip
    private_ip_address_allocation = "Static"
  }
  tags = var.tags
}

resource "azurerm_lb_backend_address_pool" "business" {
  name            = "business-backend-pool"
  loadbalancer_id = azurerm_lb.business.id
}

resource "azurerm_lb_probe" "business" {
  name            = "business-tcp-probe"
  loadbalancer_id = azurerm_lb.business.id
  protocol        = "Tcp"
  port            = var.business_app_port
}

resource "azurerm_lb_rule" "business_app" {
  name                           = "business-app"
  loadbalancer_id                = azurerm_lb.business.id
  protocol                       = "Tcp"
  frontend_port                  = var.business_app_port
  backend_port                   = var.business_app_port
  frontend_ip_configuration_name = "business-private-frontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.business.id]
  probe_id                       = azurerm_lb_probe.business.id
}

# ---------------- Data load balancer (internal) -> SQL Server VMs ----------------
# Always On listener pattern: floating IP + probe on 59999 (only the current primary answers).
resource "azurerm_lb" "sql" {
  name                = "${local.name}-sql-lb"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = "sql-listener"
    subnet_id                     = azurerm_subnet.data.id
    private_ip_address            = local.sql_lb_ip
    private_ip_address_allocation = "Static"
  }

  tags = var.tags
}

resource "azurerm_lb_backend_address_pool" "sql" {
  name            = "sql-backend-pool"
  loadbalancer_id = azurerm_lb.sql.id
}

resource "azurerm_lb_probe" "sql" {
  name                = "sql-health-probe"
  loadbalancer_id     = azurerm_lb.sql.id
  protocol            = "Tcp"
  port                = 59999
  interval_in_seconds = 5
}

resource "azurerm_lb_rule" "sql" {
  name                           = "sql-listener-rule"
  loadbalancer_id                = azurerm_lb.sql.id
  protocol                       = "Tcp"
  frontend_port                  = 1433
  backend_port                   = 1433
  frontend_ip_configuration_name = "sql-listener"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.sql.id]
  probe_id                       = azurerm_lb_probe.sql.id
  floating_ip_enabled            = true
}
