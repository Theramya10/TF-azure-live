variable "rg" {
  type = map(object({
    name     = string
    location = string
  }))
}

variable "resource_group" {
  description = "New Azure Resource Groups to create."
  type = map(object({
    name     = string
    location = string
    tags     = optional(map(string), {})
  }))
}

variable "vnet" {
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
    address_space       = list(string)
  }))
}

variable "vnet_peering" {
  type = map(object({
    name                        = string
    resource_group_name         = string
    virtual_network_name        = string
    remote_virtual_network_name = string
  }))
}

variable "subnet" {
  type = map(object({
    name                 = string
    resource_group_name  = string
    virtual_network_name = string
    address_prefixes     = list(string)
  }))
}

variable "nic" {
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
    ip_configuration = object({
      name                          = string
      subnet_name                   = string
      virtual_network_name          = string
      private_ip_address_allocation = string
    })
  }))
}

variable "firewall" {
  type = map(object({
    name                  = string
    location              = string
    resource_group_name   = string
    public_ip_name        = string
    subnet_key            = string
    ip_configuration_name = string
  }))
}

variable "public_ip" {
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
  }))
}

variable "waf_policy" {
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
    enabled             = optional(bool, true)
    mode                = optional(string, "Prevention")
    rule_set_version    = optional(string, "3.2")
    tags                = optional(map(string), {})
  }))
}

variable "application_gateway" {
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
    subnet_key          = string
    public_ip_key       = string
    waf_policy_key      = string
    listener_port       = number
    backend_port        = number
  }))
}

variable "backend_port" {
  description = "TCP port used by VM1 to reach the backend service on VM2."
  type        = number
  default     = 80
}

variable "vm_admin_passwords" {
  description = "Optional per-VM administrator passwords keyed like windows_vms. Auto-generated when omitted."
  type        = map(string)
  sensitive   = true
  default     = {}

  validation {
    condition = alltrue([
      for key, password in var.vm_admin_passwords :
      contains(keys(var.windows_vms), key) && length(password) >= 12
    ])
    error_message = "Any supplied Windows VM password must match a windows_vms key and be at least 12 characters."
  }
}

variable "windows_vms" {
  description = "Windows VMs keyed by application tier."
  type = map(object({
    vm_name             = string
    location            = string
    resource_group_name = string
    subnet_name         = string
    vm_size             = string
    admin_username      = string
    public_ip_enabled   = optional(bool, false)
  }))
}

variable "acr" {
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
    sku                 = string
  }))
}

variable "keyvault" {
  type = map(object({
    name                          = string
    location                      = string
    resource_group_name           = string
    sku                           = string
    rbac_authorization_enabled    = optional(bool, true)
    soft_delete_retention_days    = optional(number, 90)
    purge_protection_enabled      = optional(bool, true)
    public_network_access_enabled = optional(bool, false)
    network_acls = optional(object({
      bypass                     = optional(string, "AzureServices")
      default_action             = optional(string, "Deny")
      ip_rules                   = optional(set(string), [])
      virtual_network_subnet_ids = optional(set(string), [])
    }), {})
    role_assignments = optional(map(object({
      principal_id         = string
      role_definition_name = string
    })), {})
    tags = optional(map(string), {})
  }))
}

variable "aks" {
  type = map(object({
    name                 = string
    location             = string
    resource_group_name  = string
    subnet_name          = string
    virtual_network_name = string
    dns_prefix           = string
    default_node_pool = object({
      name       = string
      node_count = number
      vm_size    = string
    })
  }))
}

variable "pe_endpoints" {
  description = "Map of existing Storage Account Private Endpoints."
  type = map(object({
    pe_name             = string
    location            = string
    resource_group_name = string
    subnet_name         = string
    target_sa_name      = string
    subresource_name    = string
    dns_zone_name       = string
    vnet_names_to_link  = list(string)
  }))
}

variable "log_analytics" {
  description = "Log Analytics workspaces."
  type = map(object({
    name              = string
    location          = string
    retention_in_days = optional(number, 30)
    daily_quota_gb    = optional(number, 1)
    tags              = optional(map(string), {})
  }))
}

variable "identity" {
  description = "User-assigned managed identities."
  type = map(object({
    name                = string
    location            = string
    resource_group_name = string
    tags                = optional(map(string), {})
  }))
}

variable "bastion" {
  description = "Azure Bastion hosts."
  type = map(object({
    name                = string
    public_ip_name      = string
    location            = string
    resource_group_name = string
    subnet_key          = string
    sku                 = optional(string, "Basic")
    tags                = optional(map(string), {})
  }))
}