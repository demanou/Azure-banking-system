# ---------------- Domain: private DNS zone ----------------
# Apps connect to sql-listener.internal.local, which points to the data load balancer
# (the Always On listener IP).
resource "azurerm_private_dns_zone" "internal" {
  name                = "internal.local"
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "internal" {
  name                  = "internal-link"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.internal.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  registration_enabled  = false
  tags                  = var.tags
}

resource "azurerm_private_dns_a_record" "sql_listener" {
  name                = "sql-listener"
  zone_name           = azurerm_private_dns_zone.internal.name
  resource_group_name = azurerm_resource_group.rg.name
  ttl                 = 300
  records             = [local.sql_lb_ip]
  tags                = var.tags
}
