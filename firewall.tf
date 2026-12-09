# DMZ: Azure Firewall is the single entry point from the Internet.
# Azure Firewall (central network firewall)

# ---------------- Firewall Public IP ----------------
resource "azurerm_public_ip" "firewall" {
  name                = "${local.name}-pip-fw"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_firewall_policy" "main" {
  name                = "${local.name}-firewall-policy"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Standard"
  tags                = var.tags
}

# ---------------- Azure Firewall ----------------
resource "azurerm_firewall" "main" {
  name                = "${local.name}-azfw"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.main.id
  tags                = var.tags

  ip_configuration {
    name                 = "firewall-ipconfig"
    subnet_id            = azurerm_subnet.firewall.id
    public_ip_address_id = azurerm_public_ip.firewall.id
  }
}

resource "azurerm_firewall_policy_rule_collection_group" "main" {
  name               = "${local.name}-rcg"
  firewall_policy_id = azurerm_firewall_policy.main.id
  priority           = 100

  network_rule_collection {
    name     = "egress-vms"
    priority = 200
    action   = "Allow"
    rule {
      name                  = "http-https-dns-out"
      protocols             = ["TCP", "UDP"]
      source_addresses      = [var.subnet_prefixes.web, var.subnet_prefixes.business, var.subnet_prefixes.data]
      destination_addresses = ["*"]
      destination_ports     = ["80", "443", "53"]
    }
  }
}
