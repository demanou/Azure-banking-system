variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "prefix" {
  description = "Short, lowercase prefix used in resource names (3-8 letters or digits)."
  type        = string
  default     = "dnag"

  validation {
    # 8 characters max so that the Windows computer names (<prefix>sql1) stay within 15 characters
    condition     = can(regex("^[a-z0-9]{3,8}$", var.prefix))
    error_message = "prefix must be 3-8 lowercase letters or digits."
  }
}

variable "location" {
  description = "Azure region. Free account: 4 vCPUs per region in total."
  type        = string
  default     = "canadacentral"
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default = {
    project     = "azure-banking-system"
    environment = "dev"
    managed_by  = "terraform"
  }
}

# ---------------- Network ----------------
variable "vnet_address_space" {
  type    = list(string)
  default = ["10.20.0.0/16"]
}

variable "subnet_prefixes" {
  description = "CIDR of each subnet. Firewall and Bastion subnets must be /26 or larger."
  type        = map(string)
  default = {
    dmz      = "10.20.1.0/24"
    web      = "10.20.2.0/24"
    business = "10.20.3.0/24"
    data     = "10.20.4.0/24"
    firewall = "10.20.5.0/26" # AzureFirewallSubnet
    bastion  = "10.20.6.0/26" # AzureBastionSubnet
  }
}

# ---------------- Compute ----------------
# Free account quota = 4 vCPUs per region: 1 web + 1 business + 2 SQL VMs, 1 vCPU each.
variable "admin_username" {
  type    = string
  default = "azureadmin"
}

variable "admin_ssh_public_key" {
  description = "SSH public key content (e.g. the text of ~/.ssh/id_rsa.pub) for the Linux scale sets."
  type        = string
}

variable "web_vm_sku" {
  description = "1 vCPU, 1 GB RAM (eligible for the free account's 750 B1s hours)."
  type        = string
  default     = "Standard_F1als_v7"
}

variable "business_vm_sku" {
  type    = string
  default = "Standard_F1als_v7"
}

variable "web_instance_count" {
  description = "Keep at 1 on a free account (vCPU quota). Raise after upgrading to pay-as-you-go."
  type        = number
  default     = 1
}

variable "business_instance_count" {
  description = "Keep at 1 on a free account (vCPU quota). Raise after upgrading to pay-as-you-go."
  type        = number
  default     = 1
}

variable "business_app_port" {
  description = "Port of the business tier application behind the backend load balancer."
  type        = number
  default     = 8080
}

# ---------------- Data (IaaS SQL Server) ----------------
variable "sql_admin_login" {
  description = "SQL Server sysadmin login created by the SQL IaaS Agent extension."
  type        = string
  default     = "sqladminuser"
}

variable "sql_vm_size" {
  description = "1 vCPU, 2 GB RAM: the smallest size that runs Windows + SQL Server within the free quota (slow, lab only)."
  type        = string
  default     = "Standard_F1als_v7"
}

variable "sql_image_sku" {
  description = "SQL Server 2022 image SKU. sqldev-gen2 = Developer edition, no SQL license cost."
  type        = string
  default     = "sqldev-gen2"
}
