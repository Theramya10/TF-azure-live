rg = {
  rg1 = {
    name     = "dev"
    location = "centralindia"
  }
}

resource_group = {
  shared = {
    name     = "dev-shared-rg"
    location = "centralindia"
    tags = {
      environment = "dev"
      managed_by  = "terraform"
    }
  }
}

vnet = {
  vnet1 = {
    name                = "dev-vnet1"
    location            = "centralindia"
    resource_group_name = "dev"
    address_space       = ["10.0.0.0/16"]
  }
  vnet2 = {
    name                = "dev-vnet2"
    location            = "centralindia"
    resource_group_name = "dev"
    address_space       = ["10.1.0.0/16"]
  }
  vnet3 = {
    name                = "dev-vnet3"
    location            = "centralindia"
    resource_group_name = "dev"
    address_space       = ["10.2.0.0/16"]
  }
}

vnet_peering = {
  hubtospoke = {
    name                        = "hubtospoke"
    resource_group_name         = "dev"
    virtual_network_name        = "dev-vnet1"
    remote_virtual_network_name = "dev-vnet2"
  }
  spoketohub = {
    name                        = "spoketohub"
    resource_group_name         = "dev"
    virtual_network_name        = "dev-vnet2"
    remote_virtual_network_name = "dev-vnet1"
  }
  hubtobackend = {
    name                        = "hubtobackend"
    resource_group_name         = "dev"
    virtual_network_name        = "dev-vnet1"
    remote_virtual_network_name = "dev-vnet3"
  }
  backendtohub = {
    name                        = "backendtohub"
    resource_group_name         = "dev"
    virtual_network_name        = "dev-vnet3"
    remote_virtual_network_name = "dev-vnet1"
  }
}

subnet = {
  subnet1 = {
    name                 = "dev-subnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet1"
    address_prefixes     = ["10.0.1.0/24"]
  }
  firewall_subnet = {
    name                 = "AzureFirewallSubnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet1"
    address_prefixes     = ["10.0.2.0/26"]
  }
  aks_subnet = {
    name                 = "aks-subnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet2"
    address_prefixes     = ["10.1.1.0/24"]
  }
  application_gateway_subnet = {
    name                 = "application-gateway-subnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet1"
    address_prefixes     = ["10.0.4.0/24"]
  }
  bastion_subnet = {
    name                 = "AzureBastionSubnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet1"
    address_prefixes     = ["10.0.3.0/26"]
  }
  pep_subnet = {
    name                 = "dev-peering-subnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet2"
    address_prefixes     = ["10.1.3.0/26"]
  }
  frontend_vm_subnet = {
    name                 = "frontend-vm-subnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet2"
    address_prefixes     = ["10.1.4.0/24"]
  }
  backend_vm_subnet = {
    name                 = "backend-vm-subnet"
    resource_group_name  = "dev"
    virtual_network_name = "dev-vnet3"
    address_prefixes     = ["10.2.1.0/24"]
  }
}

nic = {
  nic1 = {
    name                = "dev-nic"
    location            = "centralindia"
    resource_group_name = "dev"
    ip_configuration = {
      name                          = "dev-ipconfig"
      subnet_name                   = "dev-subnet"
      virtual_network_name          = "dev-vnet1"
      private_ip_address_allocation = "Dynamic"
    }
  }
}

firewall = {
  fw1 = {
    name                  = "dev-firewall"
    location              = "centralindia"
    resource_group_name   = "dev"
    public_ip_name        = "dev-firewall-pip"
    subnet_key            = "firewall_subnet"
    ip_configuration_name = "dev-firewall-ipconfig"
  }
}

windows_vms = {
  spoke_vm_01 = {
    vm_name             = "spokewinvm01"
    location            = "centralindia"
    resource_group_name = "dev"
    subnet_name         = "frontend_vm_subnet"
    vm_size             = "Standard_D2as_v5"
    admin_username      = "adminuser"
    public_ip_enabled   = false
  }
  vm2 = {
    vm_name             = "dev-vm2-backend"
    location            = "centralindia"
    resource_group_name = "dev"
    subnet_name         = "backend_vm_subnet"
    vm_size             = "Standard_D2as_v5"
    admin_username      = "adminuser"
    public_ip_enabled   = false
  }
}

public_ip = {
  appgw = {
    name                = "dev-appgw-pip"
    location            = "centralindia"
    resource_group_name = "dev"
  }
}

waf_policy = {
  appgw = {
    name                = "dev-appgw-waf-policy"
    location            = "centralindia"
    resource_group_name = "dev"
    enabled             = true
    mode                = "Prevention"
    rule_set_version    = "3.2"
    tags = {
      environment = "dev"
      managed_by  = "terraform"
    }
  }
}

application_gateway = {
  appgw1 = {
    name                = "dev-appgw"
    location            = "centralindia"
    resource_group_name = "dev"
    subnet_key          = "application_gateway_subnet"
    public_ip_key       = "appgw"
    waf_policy_key      = "appgw"
    listener_port       = 80
    backend_port        = 80
  }
}

acr = {
  acr1 = {
    name                = "theramya10"
    location            = "centralindia"
    resource_group_name = "dev"
    sku                 = "Premium"
  }
}

keyvault = {
  keyvault1 = {
    name                          = "dev-theramya10-kv"
    location                      = "centralindia"
    resource_group_name           = "dev"
    sku                           = "standard"
    rbac_authorization_enabled    = true
    soft_delete_retention_days    = 7
    purge_protection_enabled      = false
    public_network_access_enabled = false
    network_acls = {
      bypass                     = "AzureServices"
      default_action             = "Deny"
      ip_rules                   = []
      virtual_network_subnet_ids = []
    }
    role_assignments = {}
    tags = {
      environment = "dev"
      managed_by  = "terraform"
    }
  }
}

aks = {
  cluster1 = {
    name                 = "dev-aks"
    location             = "centralindia"
    resource_group_name  = "dev"
    subnet_name          = "aks-subnet"
    virtual_network_name = "dev-vnet2"
    dns_prefix           = "devaks"
    default_node_pool = {
      name       = "default"
      node_count = 2
      vm_size    = "Standard_D2as_v5"
    }
  }
}

pe_endpoints = {
  app_storage_pe = {
    pe_name             = "ramyappstorage-pe"
    location            = "centralindia"
    resource_group_name = "dev"
    subnet_name         = "pep_subnet"
    target_sa_name      = "theramya10"
    subresource_name    = "blob"
    dns_zone_name       = "privatelink.blob.core.windows.net"
    vnet_names_to_link  = ["vnet1", "vnet2", "vnet3"]
  }
}

log_analytics = {
  law1 = {
    name              = "dev-theramya10-law"
    location          = "centralindia"
    retention_in_days = 30
    daily_quota_gb    = 1
    tags = {
      environment = "dev"
      managed_by  = "terraform"
    }
  }
}

identity = {
  workload = {
    name                = "dev-workload-uami"
    location            = "centralindia"
    resource_group_name = "dev"
    tags = {
      environment = "dev"
      managed_by  = "terraform"
    }
  }
}

bastion = {
  hub = {
    name                = "dev-bastion"
    public_ip_name      = "dev-bastion-pip"
    location            = "centralindia"
    resource_group_name = "dev"
    subnet_key          = "bastion_subnet"
    sku                 = "Standard"
    tags = {
      environment = "dev"
      managed_by  = "terraform"
    }
  }
}