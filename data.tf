# ---------------- Data tier (IaaS): SQL Server VMs, primary + secondary ----------------
# Behind the data load balancer (loadbalancers.tf); availability set in vmsets.tf.

locals {
  # Static IPs (a failover cluster needs fixed node addresses); computer names <= 15 characters.
  sql_nodes = {
    primary   = { ip = cidrhost(var.subnet_prefixes.data, 4), computer = "${local.name}sql1" }
    secondary = { ip = cidrhost(var.subnet_prefixes.data, 5), computer = "${local.name}sql2" }
  }
}

resource "azurerm_network_interface" "sql" {
  for_each            = local.sql_nodes
  name                = "${local.name}-${each.value.computer}-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.data.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.ip
  }
}

# Put both SQL VMs behind the data load balancer
resource "azurerm_network_interface_backend_address_pool_association" "sql" {
  for_each                = local.sql_nodes
  network_interface_id    = azurerm_network_interface.sql[each.key].id
  ip_configuration_name   = "primary"
  backend_address_pool_id = azurerm_lb_backend_address_pool.sql.id
}

resource "azurerm_windows_virtual_machine" "sql" {
  for_each            = local.sql_nodes
  name                = "${local.name}-vm-sql-${each.key}"
  computer_name       = each.value.computer
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  size                = var.sql_vm_size
  admin_username      = var.admin_username
  admin_password      = random_password.vm_admin.result
  availability_set_id = azurerm_availability_set.sql.id
  tags                = var.tags

  network_interface_ids = [
    azurerm_network_interface.sql[each.key].id
  ]

  # SQL Server 2022 Developer on Windows Server 2022 (no SQL license cost, dev/test only)
  source_image_reference {
    publisher = "MicrosoftSQLServer"
    offer     = "sql2022-ws2022"
    sku       = var.sql_image_sku
    version   = "latest"
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  depends_on = [
    azurerm_subnet_network_security_group_association.data,
    azurerm_subnet_route_table_association.data,
    azurerm_firewall_policy_rule_collection_group.main,
  ]
}

# SQL IaaS Agent extension: registers SQL Server with Azure, opens private connectivity
# on port 1433 and creates the SQL login.
resource "azurerm_mssql_virtual_machine" "sql" {
  for_each                         = local.sql_nodes
  virtual_machine_id               = azurerm_windows_virtual_machine.sql[each.key].id
  sql_license_type                 = "PAYG"
  sql_connectivity_type            = "PRIVATE"
  sql_connectivity_port            = 1433
  sql_connectivity_update_username = var.sql_admin_login
  sql_connectivity_update_password = random_password.sql_login.result
  tags                             = var.tags
}

