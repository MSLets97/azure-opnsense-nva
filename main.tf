# ============================================================
# Terraform & Provider Configuration  (FIX #1)
# Previously missing – required for azurerm, random, and null.
# ============================================================
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
}

# 1. Resource Group
resource "azurerm_resource_group" "lab" {
  name     = var.resource_group_name
  location = var.location
}

# 2. Networking (VNet & Subnets)
resource "azurerm_virtual_network" "lab" {
  name                = "VNET-${var.name_prefix}"
  address_space       = ["10.40.0.0/16"]
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
}

# FIX #2 – Dedicated WAN/untrust subnet for the OPNsense internet-facing NIC.
# Previously the WAN NIC was placed in the workload subnet, which would mix
# internet-facing traffic with internal workload VMs.
resource "azurerm_subnet" "wan" {
  name                 = "snet-wan"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = [var.wan_subnet_cidr]
}

resource "azurerm_subnet" "mgmt" {
  name                 = "snet-mgmt"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = [var.mgmt_subnet_cidr]
}

resource "azurerm_subnet" "workload" {
  name                 = "snet-workload"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = [var.workload_subnet_cidr]
}

resource "azurerm_subnet" "client" {
  name                 = "snet-client"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = [var.client_subnet_cidr]
}

# 3. Public IP for OPNsense WAN
resource "random_string" "suffix" {
  length  = 4
  special = false
  upper   = false
}

resource "azurerm_public_ip" "opnsense" {
  name                = "PIP-VM-OPNsense-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

# 4. Network Interfaces (Dual-Homed)
resource "azurerm_network_interface" "opnsense_wan" {
  name                  = "NIC-VM-OPNsense-WAN-${random_string.suffix.result}"
  location              = azurerm_resource_group.lab.location
  resource_group_name   = azurerm_resource_group.lab.name
  ip_forwarding_enabled = true
  tags                  = var.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.wan.id  # FIX #2 – was azurerm_subnet.workload.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.opnsense.id
    primary                       = true
  }
}

# FIX #5 – NSG allowing inbound SSH so the remote-exec provisioner can connect.
# Without this, Azure's default-deny policy blocks port 22 entirely, causing the
# "dial tcp <ip>:22: i/o timeout" error seen after ~15 minutes.
resource "azurerm_network_security_group" "opnsense_wan" {
  name                = "NSG-VM-OPNsense-WAN-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "Allow-SSH-Inbound"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_ssh_source_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-RDP-Inbound"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefix      = var.admin_rdp_source_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-HTTPS-Inbound"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = var.admin_ssh_source_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-WireGuard-Inbound"
    priority                   = 130
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_range     = "51820"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface_security_group_association" "opnsense_wan" {
  network_interface_id      = azurerm_network_interface.opnsense_wan.id
  network_security_group_id = azurerm_network_security_group.opnsense_wan.id
}

resource "azurerm_network_interface" "opnsense_lan" {
  name                  = "NIC-VM-OPNsense-LAN-${random_string.suffix.result}"
  location              = azurerm_resource_group.lab.location
  resource_group_name   = azurerm_resource_group.lab.name
  ip_forwarding_enabled = true
  tags                  = var.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.mgmt.id
    private_ip_address_allocation = "Dynamic"
    primary                       = true
  }
}

# 5. OPNsense Virtual Machine
resource "azurerm_virtual_machine" "opnsense" {
  name                = "VM-OPNsense-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  vm_size             = var.opnsense_vm_size

  network_interface_ids = [
    azurerm_network_interface.opnsense_wan.id,
    azurerm_network_interface.opnsense_lan.id
  ]
  primary_network_interface_id = azurerm_network_interface.opnsense_wan.id

  delete_os_disk_on_termination    = true
  delete_data_disks_on_termination = true

  storage_image_reference {
    publisher = var.freebsd_image.publisher
    offer     = var.freebsd_image.offer
    sku       = var.freebsd_image.sku
    version   = var.freebsd_image.version
  }

  plan {
    name      = var.freebsd_plan.name
    product   = var.freebsd_plan.product
    publisher = var.freebsd_plan.publisher
  }

  storage_os_disk {
    name              = "osdisk-opnsense-${random_string.suffix.result}"
    caching           = "ReadWrite"
    create_option     = "FromImage"
    managed_disk_type = "Standard_LRS"
  }

  os_profile {
    computer_name  = "opnsense${random_string.suffix.result}"
    admin_username = var.admin_username
    admin_password = var.admin_password
  }

  os_profile_linux_config {
    disable_password_authentication = false
  }

  tags = var.tags
}

# 6. Routing (Force Client Subnet through OPNsense)
resource "azurerm_route_table" "client" {
  name                = "RT-${var.name_prefix}-client-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  route {
    name                   = "DefaultViaOPNsense"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_network_interface.opnsense_lan.private_ip_address
  }
}

resource "azurerm_subnet_route_table_association" "client" {
  subnet_id      = azurerm_subnet.client.id
  route_table_id = azurerm_route_table.client.id
}

# 7. Automated OPNsense Installation
resource "null_resource" "opnsense_onboard" {
  depends_on = [azurerm_virtual_machine.opnsense]

  triggers = {
    opnsense_public_ip = azurerm_public_ip.opnsense.ip_address
  }

  connection {
    type     = "ssh"
    host     = azurerm_public_ip.opnsense.ip_address
    user     = var.admin_username
    password = var.admin_password
    timeout  = "15m"
  }

  provisioner "remote-exec" {
    on_failure = continue

    inline = [
      "fetch -o configureopnsense.sh ${var.opnsense_installer_script_url}",
      "chmod +x configureopnsense.sh",
      "echo '${var.admin_password}' | sudo -S ./configureopnsense.sh \"${var.opnsense_script_url_base}\" \"${var.opnsense_version}\" \"${cidrhost(var.mgmt_subnet_cidr, 1)}\" \"${azurerm_public_ip.opnsense.ip_address}\""
    ]
  }
}

# ============================================================
# Phase 2 — Log Forwarder + Microsoft Sentinel
# ============================================================

# 8. Log Analytics Workspace
resource "azurerm_log_analytics_workspace" "sentinel" {
  name                = "LAW-${var.name_prefix}-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

# 9. Enable Microsoft Sentinel on the workspace
resource "azurerm_sentinel_log_analytics_workspace_onboarding" "sentinel" {
  workspace_id = azurerm_log_analytics_workspace.sentinel.id
}

# 10. NIC for the log forwarder VM (private only, sits in mgmt subnet alongside OPNsense LAN)
resource "azurerm_network_interface" "forwarder" {
  name                = "NIC-VM-LogForwarder-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.mgmt.id
    private_ip_address_allocation = "Dynamic"
    primary                       = true
  }
}

# 11. Log Forwarder VM (Ubuntu 22.04)
#     cloud-init configures rsyslog to listen on UDP/TCP 514 for remote syslog from OPNsense
resource "azurerm_linux_virtual_machine" "forwarder" {
  name                            = "VM-LogForwarder-${random_string.suffix.result}"
  location                        = azurerm_resource_group.lab.location
  resource_group_name             = azurerm_resource_group.lab.name
  size                            = var.forwarder_vm_size
  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false

  network_interface_ids = [azurerm_network_interface.forwarder.id]

  custom_data = base64encode(join("\n", [
    "#!/bin/bash",
    "echo 'module(load=\"imudp\")' > /etc/rsyslog.d/10-remote-syslog.conf",
    "echo 'input(type=\"imudp\" port=\"514\")' >> /etc/rsyslog.d/10-remote-syslog.conf",
    "echo 'module(load=\"imtcp\")' >> /etc/rsyslog.d/10-remote-syslog.conf",
    "echo 'input(type=\"imtcp\" port=\"514\")' >> /etc/rsyslog.d/10-remote-syslog.conf",
    "systemctl restart rsyslog",
    "systemctl enable azureotelcollector",
    "systemctl start azureotelcollector"
  ]))

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# 12. Azure Monitor Agent — ships syslog from the forwarder VM to Log Analytics
resource "azurerm_virtual_machine_extension" "ama_forwarder" {
  name                       = "AzureMonitorLinuxAgent"
  virtual_machine_id         = azurerm_linux_virtual_machine.forwarder.id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorLinuxAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
  tags                       = var.tags

  depends_on = [azurerm_sentinel_log_analytics_workspace_onboarding.sentinel]
}

# 13. Data Collection Rule — defines what to collect (all syslog facilities) and where to send it
resource "azurerm_monitor_data_collection_rule" "syslog" {
  name                = "DCR-Syslog-${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  tags                = var.tags

  destinations {
    log_analytics {
      workspace_resource_id = azurerm_log_analytics_workspace.sentinel.id
      name                  = "sentinel-workspace"
    }
  }

  data_flow {
    streams      = ["Microsoft-Syslog"]
    destinations = ["sentinel-workspace"]
  }

  data_sources {
    syslog {
      facility_names = ["local0"]
      log_levels     = ["Debug", "Info", "Notice", "Warning", "Error", "Critical", "Alert", "Emergency"]
      name           = "opnsense-syslog"
      streams        = ["Microsoft-Syslog"]
    }
  }

  lifecycle {
    ignore_changes = all
  }
}

# 14. Associate the DCR with the forwarder VM
resource "azurerm_monitor_data_collection_rule_association" "forwarder" {
  name                    = "DCRA-LogForwarder"
  target_resource_id      = azurerm_linux_virtual_machine.forwarder.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.syslog.id
}

# ============================================================
# Phase 3 — Client & Workload VMs + Workload Routing
# ============================================================

# 15. Route table for workload subnet — forces VM-Workload1-Prod traffic through OPNsense
resource "azurerm_route_table" "workload" {
  name                = "RT-${var.name_prefix}-workload-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  route {
    name                   = "DefaultViaOPNsense"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_network_interface.opnsense_lan.private_ip_address
  }
}

resource "azurerm_subnet_route_table_association" "workload" {
  subnet_id      = azurerm_subnet.workload.id
  route_table_id = azurerm_route_table.workload.id
}

# 16. NIC — Client VM (snet-client 10.40.3.0/24)
resource "azurerm_network_interface" "client" {
  name                = "NIC-VM-Client-User1-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.client.id
    private_ip_address_allocation = "Dynamic"
    primary                       = true
  }
}

# 17. Client VM — Windows Server 2025 (simulates user workstation behind OPNsense)
resource "azurerm_windows_virtual_machine" "client" {
  name                  = "VM-Client-User1-${random_string.suffix.result}"
  computer_name         = "ClientUser1"
  location              = azurerm_resource_group.lab.location
  resource_group_name   = azurerm_resource_group.lab.name
  size                  = "Standard_B2s"
  admin_username        = var.admin_username
  admin_password        = var.admin_password
  network_interface_ids = [azurerm_network_interface.client.id]

  vtpm_enabled        = true
  secure_boot_enabled = true

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2025-datacenter-g2"
    version   = "latest"
  }

  tags = var.tags
}

# 18. NIC — Workload VM (snet-workload 10.40.2.0/24)
resource "azurerm_network_interface" "workload" {
  name                = "NIC-VM-Workload1-Prod-${random_string.suffix.result}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.workload.id
    private_ip_address_allocation = "Dynamic"
    primary                       = true
  }
}

# 19. Workload VM — Ubuntu 24.04 LTS (simulates production server being protected)
resource "azurerm_linux_virtual_machine" "workload" {
  name                            = "VM-Workload1-Prod-${random_string.suffix.result}"
  location                        = azurerm_resource_group.lab.location
  resource_group_name             = azurerm_resource_group.lab.name
  size                            = "Standard_B2s"
  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false
  network_interface_ids           = [azurerm_network_interface.workload.id]

  vtpm_enabled        = true
  secure_boot_enabled = true

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  tags = var.tags
}

# ============================================================
# Phase 3b — VNet Flow Logs → Sentinel
# ============================================================

# 20. Storage account for VNet flow logs (raw JSON blobs, 7-day retention)
resource "azurerm_storage_account" "flowlogs" {
  name                     = "stflowlogs${random_string.suffix.result}"
  resource_group_name      = azurerm_resource_group.lab.name
  location                 = azurerm_resource_group.lab.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = var.tags
}

# 22. VNet Flow Log — managed via Azure Portal (intentionally not in Terraform)
#     Reason: NSG flow logs blocked by Azure since June 30 2025.
#             VNet flow logs require azurerm 4.x but upgrading breaks azurerm_virtual_machine (OPNsense).
#     Storage account below is Terraform-managed. Flow log is portal-created pointing at stflowlogs{suffix}.
#     Portal resource: Network Watcher → Flow logs → VNET-LogForwarder-flowlog
#     Traffic Analytics → LAW-LogForwarder-{suffix} → AzureNetworkAnalytics_CL in Sentinel

# ============================================================
# Phase 4 — Suricata IPS on OPNsense 25.7
# ============================================================
# Connects to the OPNsense REST API over localhost (from the SSH session) to:
#   • Enable Suricata in IPS (inline-blocking) or IDS (detection-only) mode
#   • Monitor the WAN interface
#   • Enable ET Open (Emerging Threats) ruleset and download rules
#   • Enable syslog output so alerts flow to the log forwarder → Sentinel
#
# Prerequisite: configureopnsense.sh must set the OPNsense root password
# to match var.admin_password, which is the default behaviour of the
# HoussemDellai lab script used in opnsense_onboard above.

resource "null_resource" "opnsense_ips" {
  count      = var.enable_ips ? 1 : 0
  depends_on = [null_resource.opnsense_onboard]

  triggers = {
    opnsense_public_ip = azurerm_public_ip.opnsense.ip_address
    ips_block_mode     = tostring(var.ips_block_mode)
  }

  connection {
    type     = "ssh"
    host     = azurerm_public_ip.opnsense.ip_address
    user     = var.admin_username
    password = var.admin_password
    timeout  = "15m"
  }

  provisioner "file" {
    content = templatefile("${path.module}/scripts/configure_ips.py.tpl", {
      api_user         = var.opnsense_api_user
      api_password     = var.admin_password
      ips_mode         = var.ips_block_mode ? "1" : "0"
      opnsense_version = var.opnsense_version
    })
    destination = "/tmp/configure_ips.py"
  }

  provisioner "remote-exec" {
    inline = [
      "python3 /tmp/configure_ips.py",
      "rm -f /tmp/configure_ips.py",
    ]
  }
}
