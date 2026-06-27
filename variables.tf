variable "location" {
  type    = string
  default = "westeurope"
}

variable "name_prefix" {
  type    = string
  default = "LogForwarder"
}

variable "resource_group_name" {
  type    = string
  default = "RG-LogForwarder-Lab"
}

# FIX #2 – Added dedicated WAN subnet variable for OPNsense's internet-facing NIC.
variable "wan_subnet_cidr" {
  type    = string
  default = "10.40.0.0/24"
}

variable "mgmt_subnet_cidr" {
  type    = string
  default = "10.40.1.0/24"
}

variable "workload_subnet_cidr" {
  type    = string
  default = "10.40.2.0/24"
}

variable "client_subnet_cidr" {
  type    = string
  default = "10.40.3.0/24"
}

# FIX #5 – Source IP/CIDR allowed to SSH into OPNsense for provisioning.
# Lock this down to your own public IP (e.g. "203.0.113.10/32") rather than
# leaving it open to the internet. Find yours at: https://ifconfig.me
variable "admin_ssh_source_cidr" {
  type    = string
  default = "*" # Override in tfvars with your actual public IP: "x.x.x.x/32"
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "admin_password" {
  type      = string
  sensitive = true
}

variable "opnsense_vm_size" {
  type    = string
  default = "Standard_B1ms"
}

variable "freebsd_image" {
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
}

variable "freebsd_plan" {
  type = object({
    name      = string
    product   = string
    publisher = string
  })
}

variable "opnsense_installer_script_url" {
  type = string
}

variable "opnsense_script_url_base" {
  type    = string
  default = "https://raw.githubusercontent.com/HoussemDellai/azure-network-course/refs/heads/main/205_nva_opnsense/scripts/"
}

variable "opnsense_version" {
  type    = string
  default = "25.7"
}

variable "tags" {
  type = map(string)
  default = {
    Project     = "logforwarder-sentinel"
    Environment = "lab"
    ManagedBy   = "terraform"
  }
}

# New change applied on 2026/04/05 at 09:41
# The source IP address allowed to RDP into your Windows machines.
# Like the SSH variable, change "*" to your specific Public IP for security.


variable "admin_rdp_source_cidr" {
  type        = string
  default     = "*" 
  description = "The Public IP allowed to RDP into the VMs. Use '*' for all or 'x.x.x.x/32' for your IP."
}

variable "rdp_port" {
  type    = number
  default = 3389
}

# Phase 2
variable "forwarder_vm_size" {
  type        = string
  default     = "Standard_B2s"
  description = "Size of the Ubuntu log forwarder VM"
}

# Phase 4 — Suricata IPS
variable "enable_ips" {
  type        = bool
  default     = true
  description = "Configure Suricata IPS on OPNsense via the management API after initial provisioning."
}

variable "ips_block_mode" {
  type        = bool
  default     = true
  description = "true = IPS inline-blocking mode (drops malicious packets); false = IDS detection-only mode."
}

variable "opnsense_api_user" {
  type        = string
  default     = "root"
  description = "OPNsense web-UI username for API access. Separate from the FreeBSD OS admin_username. The configureopnsense.sh script must set this user's password to admin_password."
}