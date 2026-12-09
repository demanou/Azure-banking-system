resource "random_password" "vm_admin" {
  length           = 20
  special          = true
  override_special = "!#%*-_+="
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "random_password" "sql_login" {
  length           = 20
  special          = true
  override_special = "!#%*-_+="
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

# ---------------- Linux Web VM Scale Set ----------------
# NGINX serves a page and proxies /api/ to the business tier load balancer.
resource "azurerm_linux_virtual_machine_scale_set" "web" {
  name                            = "${local.name}-vmss-web"
  location                        = azurerm_resource_group.rg.location
  resource_group_name             = azurerm_resource_group.rg.name
  sku                             = var.web_vm_sku
  instances                       = var.web_instance_count
  admin_username                  = var.admin_username
  disable_password_authentication = true
  upgrade_mode                    = "Manual"
  overprovision                   = false
  tags                            = var.tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.admin_ssh_public_key
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    storage_account_type = "StandardSSD_LRS"
    caching              = "ReadWrite"
  }

  network_interface {
    name    = "web-nic"
    primary = true
    ip_configuration {
      name                                   = "web-ipconfig"
      primary                                = true
      subnet_id                              = azurerm_subnet.web.id
      load_balancer_backend_address_pool_ids = [azurerm_lb_backend_address_pool.web.id]
    }
  }

  custom_data = base64encode(<<-CLOUDINIT
    #cloud-config
    package_update: true
    packages:
      - nginx
    write_files:
      - path: /opt/setup-web.sh
        permissions: "0755"
        content: |
          #!/bin/bash
          cat > /etc/nginx/sites-available/default <<'EOF'
          server {
              listen 80 default_server;
              listen [::]:80 default_server;
              root /var/www/html;
              index index.html;
              location / {
                  try_files $uri $uri/ =404;
              }
              location /api/ {
                  proxy_pass http://${local.business_lb_ip}:${var.business_app_port}/;
                  proxy_connect_timeout 5s;
              }
          }
          EOF
          echo "<h1>Azure Web Tier - ${local.name}</h1><p>Served by: $(hostname)</p><p><a href='/api/'>Call the business tier</a></p>" > /var/www/html/index.html
          systemctl enable nginx
          systemctl restart nginx
    runcmd:
      - bash /opt/setup-web.sh
  CLOUDINIT
  )

  depends_on = [
    azurerm_subnet_network_security_group_association.web,
    azurerm_lb_rule.web_http
  ]
}

# ---------------- Linux Business VM Scale Set ----------------
# NGINX listens on var.business_app_port (8080), the port used by the backend LB, probe and NSG.
resource "azurerm_linux_virtual_machine_scale_set" "business" {
  name                            = "${local.name}-vmss-business"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  sku                             = var.business_vm_sku
  instances                       = var.business_instance_count
  admin_username                  = var.admin_username
  disable_password_authentication = true
  upgrade_mode                    = "Manual"
  overprovision                   = false
  tags                            = var.tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.admin_ssh_public_key
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    storage_account_type = "StandardSSD_LRS"
    caching              = "ReadWrite"
  }

  network_interface {
    name    = "business-nic"
    primary = true
    ip_configuration {
      name                                   = "business-ipconfig"
      primary                                = true
      subnet_id                              = azurerm_subnet.business.id
      load_balancer_backend_address_pool_ids = [azurerm_lb_backend_address_pool.business.id]
    }
  }

  custom_data = base64encode(<<-CLOUDINIT
    #cloud-config
    package_update: true
    packages:
      - nginx
    write_files:
      - path: /opt/setup-business.sh
        permissions: "0755"
        content: |
          #!/bin/bash
          cat > /etc/nginx/sites-available/default <<'EOF'
          server {
              listen ${var.business_app_port} default_server;
              listen [::]:${var.business_app_port} default_server;
              root /var/www/html;
              index index.html;
              location / {
                  try_files $uri $uri/ =404;
              }
          }
          EOF
          echo "<h1>Azure Business Tier - ${local.name}</h1><p>Served by: $(hostname)</p>" > /var/www/html/index.html
          systemctl enable nginx
          systemctl restart nginx
    runcmd:
      - bash /opt/setup-business.sh
  CLOUDINIT
  )

  # Egress (apt install nginx) goes through the firewall: routes and rules must exist first.
  depends_on = [
    azurerm_subnet_network_security_group_association.business,
    azurerm_subnet_route_table_association.business,
    azurerm_firewall_policy_rule_collection_group.main,
    azurerm_lb_rule.business_app
  ]
}

# ---------------- Availability set for the SQL Server VMs (see data.tf) ----------------
resource "azurerm_availability_set" "sql" {
  name                = "${local.name}-sql-avset"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  managed             = true
  tags                = var.tags
}
