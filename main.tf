# 1. Existing RG lookup ("dev") + new RG ("dev-shared-rg")
module "rg" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/rg?ref=v1.0.0"
  rg     = var.rg
}

module "resource_group" {
  source         = "git::https://github.com/Theramya10/TF-practice-1.git//module/resource_group?ref=v1.0.0"
  resource_group = var.resource_group
}

# 2. Networking (VNets, Peering, Subnets, Management NIC)
module "vnet" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/vnet?ref=v1.0.0"
  vnet       = var.vnet
  depends_on = [module.rg]
}

module "peering" {
  source       = "git::https://github.com/Theramya10/TF-practice-1.git//module/peering?ref=v1.0.0"
  vnet_peering = var.vnet_peering
  depends_on   = [module.vnet]
}

module "subnet" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/subnet?ref=v1.0.0"
  subnet     = var.subnet
  depends_on = [module.vnet]
}

module "nic" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/nic?ref=v1.0.0"
  nic        = var.nic
  depends_on = [module.subnet]
}

# 3. Zero-prompt Windows VM passwords (uses var.vm_admin_passwords if provided, else auto-generates)
resource "random_password" "vm_admin" {
  for_each         = var.windows_vms
  length           = 20
  special          = true
  override_special = "!@#%&*-_=+"
}

module "windows_vm" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/vm?ref=v1.0.0"

  windows_vms = {
    for k, v in var.windows_vms : k => {
      vm_name             = v.vm_name
      location            = v.location
      resource_group_name = v.resource_group_name
      subnet_id           = module.subnet.subnet_ids[v.subnet_name]
      vm_size             = v.vm_size
      admin_username      = v.admin_username
      public_ip_enabled   = v.public_ip_enabled
    }
  }

  admin_passwords = {
    for k, v in var.windows_vms :
    k => coalesce(try(var.vm_admin_passwords[k], null), random_password.vm_admin[k].result)
  }
}

# 4. Internal Load Balancer in backend spoke (vnet3)
module "load_balancer" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/load_balancer?ref=v1.0.0"

  load_balancer = {
    backend_ilb = {
      name                = "dev-backend-ilb"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      sku                 = "Standard"
      sku_tier            = "Regional"
      frontends = {
        internal = {
          name                          = "backend-ilb-frontend"
          subnet_id                     = module.subnet.subnet_ids["backend_vm_subnet"]
          private_ip_address_allocation = "Dynamic"
        }
      }
      backend_pools = {
        vm2_pool = {
          name = "vm2-backend-pool"
        }
      }
      probes = {
        http_probe = {
          name         = "backend-http-probe"
          protocol     = "Http"
          port         = var.backend_port
          request_path = "/"
        }
      }
      rules = {
        http_rule = {
          name             = "backend-http-rule"
          protocol         = "Tcp"
          frontend_port    = var.backend_port
          backend_port     = var.backend_port
          frontend_key     = "internal"
          backend_pool_key = "vm2_pool"
          probe_key        = "http_probe"
        }
      }
      tags = {
        environment = "dev"
        managed_by  = "terraform"
      }
    }
  }
}

# 5. Azure Bastion in Hub (AzureBastionSubnet)
module "bastion" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/bastion?ref=v1.0.0"

  bastion = {
    for k, v in var.bastion : k => {
      name                = v.name
      public_ip_name      = v.public_ip_name
      location            = v.location
      resource_group_name = v.resource_group_name
      subnet_id           = module.subnet.subnet_ids[v.subnet_key]
      sku                 = v.sku
      tags                = v.tags
    }
  }
}

# 6. Azure Firewall Policy & Firewall
module "firewall_policy" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/firewall_policy?ref=v1.0.0"

  firewall_policies = {
    fw1 = {
      name                     = "dev-firewall-policy"
      location                 = var.firewall["fw1"].location
      resource_group_name      = module.rg.resource_group_names["rg1"]
      sku                      = "Standard"
      threat_intelligence_mode = "Alert"
      tags = {
        environment = "dev"
        managed_by  = "terraform"
      }
    }
  }

  rule_collection_groups = {
    workload_traffic = {
      firewall_policy_key = "fw1"
      name                = "dev-workload-network-rules"
      priority            = 100
      network_rule_collections = {
        appgw_to_vm1 = {
          name     = "allow-appgw-to-vm1"
          priority = 100
          action   = "Allow"
          rules = {
            http_backend = {
              name                  = "appgw-health-probes-and-http-to-vm1"
              protocols             = ["TCP"]
              source_addresses      = [var.subnet[var.application_gateway["appgw1"].subnet_key].address_prefixes[0]]
              destination_addresses = [module.windows_vm.vm_private_ip_addresses["spoke_vm_01"]]
              destination_ports     = [tostring(var.application_gateway["appgw1"].backend_port)]
            }
          }
        }
        vm1_to_vm2 = {
          name     = "allow-vm1-to-vm2"
          priority = 200
          action   = "Allow"
          rules = {
            backend_service = {
              name                  = "vm1-to-vm2-backend-service"
              protocols             = ["TCP"]
              source_addresses      = [module.windows_vm.vm_private_ip_addresses["spoke_vm_01"]]
              destination_addresses = [module.windows_vm.vm_private_ip_addresses["vm2"]]
              destination_ports     = [tostring(var.backend_port)]
            }
          }
        }
        workload_web_egress = {
          name     = "allow-workload-http-https-egress"
          priority = 300
          action   = "Allow"
          rules = {
            vm1_web_egress = {
              name                  = "vm1-http-https-egress"
              protocols             = ["TCP"]
              source_addresses      = [var.subnet[var.windows_vms["spoke_vm_01"].subnet_name].address_prefixes[0]]
              destination_addresses = ["*"]
              destination_ports     = ["80", "443"]
            }
            vm2_web_egress = {
              name                  = "vm2-http-https-egress"
              protocols             = ["TCP"]
              source_addresses      = [var.subnet[var.windows_vms["vm2"].subnet_name].address_prefixes[0]]
              destination_addresses = ["*"]
              destination_ports     = ["80", "443"]
            }
          }
        }
      }
    }
  }
}

module "firewall" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/firewall?ref=v1.0.0"

  firewall = {
    for key, firewall in var.firewall : key => {
      name                = firewall.name
      location            = firewall.location
      resource_group_name = firewall.resource_group_name
      public_ip_name      = firewall.public_ip_name
      subnet_id           = module.subnet.subnet_ids[firewall.subnet_key]
      firewall_policy_id  = module.firewall_policy.firewall_policy_ids[key]
      ip_configuration = {
        name = firewall.ip_configuration_name
      }
    }
  }
}

# 7. ACR, Key Vault, AKS, Managed Identity & RBAC Role Assignments
module "acr" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/acr?ref=v1.0.0"
  acr        = var.acr
  depends_on = [module.rg]
}

module "keyvault" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/keyvault?ref=v1.0.0"
  keyvault   = var.keyvault
  depends_on = [module.rg]
}

module "aks" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/aks?ref=v1.0.0"
  aks        = var.aks
  depends_on = [module.subnet]
}

module "identity" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/identity?ref=v1.0.0"
  identity   = var.identity
  depends_on = [module.rg]
}

module "role_assignment" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/role_assignment?ref=v1.0.0"

  role_assignments = {
    aks_acr_pull = {
      scope                            = module.acr.acr_ids["acr1"]
      role_definition_name             = "AcrPull"
      principal_id                     = module.aks.aks_kubelet_identity_object_ids["cluster1"]
      skip_service_principal_aad_check = true
      description                      = "Allow dev-aks kubelet identity to pull images from private ACR."
    }
    workload_kv_secrets_user = {
      scope                            = module.keyvault.keyvault_ids["keyvault1"]
      role_definition_name             = "Key Vault Secrets User"
      principal_id                     = module.identity.identity_principal_ids["workload"]
      skip_service_principal_aad_check = true
      description                      = "Allow dev workload identity to read secrets from Key Vault."
    }
  }
}

# 8. Private DNS Zones & Storage Private Endpoint
module "private_dns_zone" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/private_dns_zone?ref=v1.0.0"

  private_dns_zones = {
    keyvault = {
      name                = "privatelink.vaultcore.azure.net"
      resource_group_name = module.rg.resource_group_names["rg1"]
      virtual_network_links = {
        for vnet_key, vnet_id in module.vnet.vnet_ids : vnet_key => {
          name               = "kv-${vnet_key}-link"
          virtual_network_id = vnet_id
        }
      }
      tags = {
        environment = "dev"
        managed_by  = "terraform"
      }
    }
    acr = {
      name                = "privatelink.azurecr.io"
      resource_group_name = module.rg.resource_group_names["rg1"]
      virtual_network_links = {
        for vnet_key, vnet_id in module.vnet.vnet_ids : vnet_key => {
          name               = "acr-${vnet_key}-link"
          virtual_network_id = vnet_id
        }
      }
      tags = {
        environment = "dev"
        managed_by  = "terraform"
      }
    }
  }
}

data "azurerm_storage_account" "existing_sa" {
  for_each            = var.pe_endpoints
  name                = each.value.target_sa_name
  resource_group_name = each.value.resource_group_name
}

module "private_endpoints" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/private_endpoint?ref=v1.0.0"

  private_endpoints = {
    for k, v in var.pe_endpoints : k => {
      pe_name             = v.pe_name
      location            = v.location
      resource_group_name = v.resource_group_name
      subnet_id           = module.subnet.subnet_ids[v.subnet_name]
      target_resource_id  = data.azurerm_storage_account.existing_sa[k].id
      subresource_name    = v.subresource_name
      dns_zone_name       = v.dns_zone_name
      vnet_links = {
        for vnet_name in v.vnet_names_to_link : vnet_name => module.vnet.vnet_ids[vnet_name]
      }
    }
  }
}

# 9. Public IP, WAF Policy & Application Gateway
module "public_ip" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/public_ip?ref=v1.0.0"
  public_ip  = var.public_ip
  depends_on = [module.rg]
}

module "waf_policy" {
  source     = "git::https://github.com/Theramya10/TF-practice-1.git//module/waf_policy?ref=v1.0.0"
  waf_policy = var.waf_policy
  depends_on = [module.rg]
}

module "application_gateway" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/application_gateway?ref=v1.0.0"

  application_gateway = {
    for key, gateway in var.application_gateway : key => {
      name                = gateway.name
      location            = gateway.location
      resource_group_name = gateway.resource_group_name
      subnet_id           = module.subnet.subnet_ids[gateway.subnet_key]
      sku_name            = "WAF_v2"
      sku_tier            = "WAF_v2"
      capacity            = 2
      firewall_policy_id  = module.waf_policy.waf_policy_ids[gateway.waf_policy_key]
      frontend_ip_configurations = {
        public = {
          name                 = "public-frontend"
          public_ip_address_id = module.public_ip.public_ip_ids[gateway.public_ip_key]
        }
      }
      frontend_ports = {
        http = {
          name = "http"
          port = gateway.listener_port
        }
      }
      backend_address_pools = {
        vm1 = {
          name         = "vm1-backend-pool"
          ip_addresses = [module.windows_vm.vm_private_ip_addresses["spoke_vm_01"]]
        }
      }
      backend_http_settings = {
        vm1_http = {
          name                  = "vm1-http-settings"
          port                  = gateway.backend_port
          protocol              = "Http"
          path                  = "/"
          request_timeout       = 30
          cookie_based_affinity = "Disabled"
          probe_name            = "vm1-http-probe"
        }
      }
      http_listeners = {
        public_http = {
          name                           = "public-http-listener"
          frontend_ip_configuration_name = "public-frontend"
          frontend_port_name             = "http"
          protocol                       = "Http"
        }
      }
      request_routing_rules = {
        vm1_http = {
          name                       = "route-to-vm1"
          rule_type                  = "Basic"
          priority                   = 100
          http_listener_name         = "public-http-listener"
          backend_address_pool_name  = "vm1-backend-pool"
          backend_http_settings_name = "vm1-http-settings"
        }
      }
      probes = {
        vm1_http = {
          name     = "vm1-http-probe"
          protocol = "Http"
          host     = module.windows_vm.vm_private_ip_addresses["spoke_vm_01"]
          path     = "/"
          port     = gateway.backend_port
        }

      }
      tags = {
        environment = "dev"
        managed_by  = "terraform"
      }
    }
  }

  depends_on = [module.peering, module.subnet_association]
}

# 10. Route Tables, NSGs & Subnet Associations
module "route_table" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/route_table?ref=v1.0.0"

  route_table = {
    appgw_to_vm1 = {
      name                = "dev-appgw-to-vm1-rt"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      routes = {
        default_to_internet = {
          name           = "default-to-internet"
          address_prefix = "0.0.0.0/0"
          next_hop_type  = "Internet"
        }
        to_vm1_through_firewall = {
          name                   = "to-vm1-through-firewall"
          address_prefix         = var.subnet[var.windows_vms["spoke_vm_01"].subnet_name].address_prefixes[0]
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = module.firewall.firewall_private_ip_addresses["fw1"]
        }
      }
    }
    vm1_to_vm2 = {
      name                = "dev-vm1-to-vm2-rt"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      routes = {
        to_appgw = {
          name                   = "to-appgw-through-firewall"
          address_prefix         = var.subnet[var.application_gateway["appgw1"].subnet_key].address_prefixes[0]
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = module.firewall.firewall_private_ip_addresses["fw1"]
        }
        to_vm2 = {
          name                   = "to-vm2-through-firewall"
          address_prefix         = var.subnet[var.windows_vms["vm2"].subnet_name].address_prefixes[0]
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = module.firewall.firewall_private_ip_addresses["fw1"]
        }
        default_to_firewall = {
          name                   = "default-to-firewall"
          address_prefix         = "0.0.0.0/0"
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = module.firewall.firewall_private_ip_addresses["fw1"]
        }
      }
    }
    vm2_to_vm1 = {
      name                = "dev-vm2-to-vm1-rt"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      routes = {
        to_vm1 = {
          name                   = "to-vm1-through-firewall"
          address_prefix         = var.subnet[var.windows_vms["spoke_vm_01"].subnet_name].address_prefixes[0]
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = module.firewall.firewall_private_ip_addresses["fw1"]
        }
        default_to_firewall = {
          name                   = "default-to-firewall"
          address_prefix         = "0.0.0.0/0"
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = module.firewall.firewall_private_ip_addresses["fw1"]
        }
      }
    }
  }
}

module "nsg" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/nsg?ref=v1.0.0"

  nsg = {
    appgw = {
      name                = "dev-appgw-nsg"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      security_rules = {
        allow_internet_http_https = {
          name                       = "allow-internet-http-https"
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_ranges    = ["80", "443"]
          source_address_prefix      = "Internet"
          destination_address_prefix = "*"
        }
        allow_gateway_manager = {
          name                       = "allow-gateway-manager"
          priority                   = 110
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = "65200-65535"
          source_address_prefix      = "GatewayManager"
          destination_address_prefix = "*"
        }
        allow_azure_load_balancer = {
          name                       = "allow-azure-load-balancer"
          priority                   = 120
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "*"
          source_port_range          = "*"
          destination_port_range     = "*"
          source_address_prefix      = "AzureLoadBalancer"
          destination_address_prefix = "*"
        }
        deny_unsolicited_inbound = {
          name                       = "deny-unsolicited-inbound"
          priority                   = 4090
          direction                  = "Inbound"
          access                     = "Deny"
          protocol                   = "*"
          source_port_range          = "*"
          destination_port_range     = "*"
          source_address_prefix      = "*"
          destination_address_prefix = "*"
        }
        allow_appgw_internet_control_plane = {
          name                       = "allow-internet-control-plane-outbound"
          priority                   = 200
          direction                  = "Outbound"
          access                     = "Allow"
          protocol                   = "*"
          source_port_range          = "*"
          destination_port_range     = "*"
          source_address_prefix      = "*"
          destination_address_prefix = "Internet"
        }
        allow_appgw_to_vm1_backend = {
          name                       = "allow-appgw-to-vm1-backend"
          priority                   = 210
          direction                  = "Outbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = tostring(var.application_gateway["appgw1"].backend_port)
          source_address_prefix      = "*"
          destination_address_prefix = var.subnet[var.windows_vms["spoke_vm_01"].subnet_name].address_prefixes[0]
        }
      }
    }
    vm1 = {
      name                = "dev-vm1-nsg"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      security_rules = {
        allow_application_gateway = {
          name                       = "allow-appgw-to-vm1"
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = tostring(var.application_gateway["appgw1"].backend_port)
          source_address_prefix      = var.subnet.application_gateway_subnet.address_prefixes[0]
          destination_address_prefix = "*"
        }
        allow_bastion_rdp = {
          name                       = "allow-bastion-rdp-to-vm1"
          priority                   = 120
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = "3389"
          source_address_prefix      = var.subnet.bastion_subnet.address_prefixes[0]
          destination_address_prefix = "*"
        }
        allow_vm1_to_vm2 = {
          name                       = "allow-vm1-to-vm2-backend"
          priority                   = 110
          direction                  = "Outbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = tostring(var.backend_port)
          source_address_prefix      = "*"
          destination_address_prefix = var.subnet[var.windows_vms["vm2"].subnet_name].address_prefixes[0]
        }
        deny_other_virtual_network_inbound = {
          name                       = "deny-other-vnet-inbound"
          priority                   = 4090
          direction                  = "Inbound"
          access                     = "Deny"
          protocol                   = "*"
          source_port_range          = "*"
          destination_port_range     = "*"
          source_address_prefix      = "*"
          destination_address_prefix = "*"
        }
      }
    }
    vm2 = {
      name                = "dev-vm2-nsg"
      location            = var.rg.rg1.location
      resource_group_name = module.rg.resource_group_names["rg1"]
      security_rules = {
        allow_vm1_backend = {
          name                       = "allow-vm1-to-vm2-backend"
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = tostring(var.backend_port)
          source_address_prefix      = var.subnet[var.windows_vms["spoke_vm_01"].subnet_name].address_prefixes[0]
          destination_address_prefix = "*"
        }
        allow_bastion_rdp = {
          name                       = "allow-bastion-rdp-to-vm2"
          priority                   = 120
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_port_range          = "*"
          destination_port_range     = "3389"
          source_address_prefix      = var.subnet.bastion_subnet.address_prefixes[0]
          destination_address_prefix = "*"
        }
        deny_other_virtual_network_inbound = {
          name                       = "deny-other-vnet-inbound"
          priority                   = 4090
          direction                  = "Inbound"
          access                     = "Deny"
          protocol                   = "*"
          source_port_range          = "*"
          destination_port_range     = "*"
          source_address_prefix      = "*"
          destination_address_prefix = "*"
        }
      }
    }
  }
}

module "subnet_association" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/subnet_association?ref=v1.0.0"

  subnet_associations = {
    appgw = {
      subnet_id                 = module.subnet.subnet_ids[var.application_gateway["appgw1"].subnet_key]
      network_security_group_id = module.nsg.nsg_ids["appgw"]
      route_table_id            = module.route_table.route_table_ids["appgw_to_vm1"]
    }
    vm1 = {
      subnet_id                 = module.subnet.subnet_ids[var.windows_vms["spoke_vm_01"].subnet_name]
      network_security_group_id = module.nsg.nsg_ids["vm1"]
      route_table_id            = module.route_table.route_table_ids["vm1_to_vm2"]
    }
    vm2 = {
      subnet_id                 = module.subnet.subnet_ids[var.windows_vms["vm2"].subnet_name]
      network_security_group_id = module.nsg.nsg_ids["vm2"]
      route_table_id            = module.route_table.route_table_ids["vm2_to_vm1"]
    }
  }
}

# 11. Log Analytics & Diagnostic Settings
module "log_analytics" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/log_analytics?ref=v1.0.0"

  log_analytics = {
    for k, v in var.log_analytics : k => {
      name                = v.name
      location            = v.location
      resource_group_name = module.resource_group.resource_group_names["shared"]
      retention_in_days   = v.retention_in_days
      daily_quota_gb      = v.daily_quota_gb
      tags                = v.tags
    }
  }
}

module "diagnostic_settings" {
  source = "git::https://github.com/Theramya10/TF-practice-1.git//module/diagnostic_settings?ref=v1.0.0"

  diagnostic_settings = {
    firewall_diag = {
      name                           = "dev-firewall-diag"
      target_resource_id             = module.firewall.firewall_ids["fw1"]
      log_analytics_workspace_id     = module.log_analytics.workspace_ids["law1"]
      log_analytics_destination_type = "AzureDiagnostics"
      log_categories                 = ["AzureFirewallNetworkRule", "AzureFirewallApplicationRule"]
      metric_categories              = ["AllMetrics"]
    }
    appgw_diag = {
      name                           = "dev-appgw-diag"
      target_resource_id             = module.application_gateway.application_gateway_ids["appgw1"]
      log_analytics_workspace_id     = module.log_analytics.workspace_ids["law1"]
      log_analytics_destination_type = "AzureDiagnostics"
      log_categories                 = ["ApplicationGatewayAccessLog", "ApplicationGatewayFirewallLog"]
      metric_categories              = ["AllMetrics"]
    }
  }
}