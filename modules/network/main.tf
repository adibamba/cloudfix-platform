# Hub-and-spoke network. The hub holds shared services; the spoke holds the workload.
# Lab trade-off (ADR 0005): no Azure Firewall / VPN Gateway / Bastion in the hub, to save credit.

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-hub-${var.env}"
  location            = var.location
  resource_group_name = var.rg_name
  address_space       = [var.hub_cidr]
  tags                = var.tags
}

resource "azurerm_subnet" "hub_shared" {
  name                 = "snet-shared"
  resource_group_name  = var.rg_name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.hub_cidr, 8, 1)] # e.g. 10.0.1.0/24
}

resource "azurerm_virtual_network" "spoke" {
  name                = "vnet-spoke-app-${var.env}"
  location            = var.location
  resource_group_name = var.rg_name
  address_space       = [var.spoke_cidr]
  tags                = var.tags
}

# Container Apps needs its own delegated subnet. /27 is the minimum for a workload-profiles environment.
resource "azurerm_subnet" "apps" {
  name                 = "snet-apps"
  resource_group_name  = var.rg_name
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = [cidrsubnet(var.spoke_cidr, 11, 0)] # e.g. 10.1.0.0/27

  delegation {
    name = "aca"
    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# Peering is not transitive and must be created in both directions.
resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                      = "peer-hub-to-spoke"
  resource_group_name       = var.rg_name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.spoke.id
  allow_forwarded_traffic   = true
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                      = "peer-spoke-to-hub"
  resource_group_name       = var.rg_name
  virtual_network_name      = azurerm_virtual_network.spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_forwarded_traffic   = true
}

# NSGs: allow only what is needed from the Internet, deny the rest.
# Default rules still allow VNet-internal traffic and Azure Load Balancer probes, which Container Apps needs.
resource "azurerm_network_security_group" "apps" {
  name                = "nsg-apps-${var.env}"
  location            = var.location
  resource_group_name = var.rg_name
  tags                = var.tags

  security_rule {
    name                       = "allow-https-in"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["443"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "deny-internet-in"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "shared" {
  name                = "nsg-shared-${var.env}"
  location            = var.location
  resource_group_name = var.rg_name
  tags                = var.tags

  security_rule {
    name                       = "deny-internet-in"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "apps" {
  subnet_id                 = azurerm_subnet.apps.id
  network_security_group_id = azurerm_network_security_group.apps.id
}

resource "azurerm_subnet_network_security_group_association" "shared" {
  subnet_id                 = azurerm_subnet.hub_shared.id
  network_security_group_id = azurerm_network_security_group.shared.id
}
