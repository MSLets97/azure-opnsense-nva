location            = "westeurope"
name_prefix         = "LogForwarder"
resource_group_name = "RG-LogForwarder-Lab"

admin_username = "azureuser"
# FIX #4 – Do NOT store passwords in tfvars (committed to source control).
# Set the password via environment variable instead:
#   export TF_VAR_admin_password="YourSecurePassword123!"
# admin_password = "<removed>"

# FIX #2 – Added dedicated WAN subnet for OPNsense's internet-facing NIC
wan_subnet_cidr = "10.40.0.0/24"

freebsd_image = {
  publisher = "thefreebsdfoundation"
  offer     = "freebsd-14_1"
  sku       = "14_1-release-amd64-gen2-ufs"
  version   = "latest"
}

freebsd_plan = {
  name      = "14_1-release-amd64-gen2-ufs"
  product   = "freebsd-14_1"
  publisher = "thefreebsdfoundation"
}

# FIX #5 – Replace with your actual public IP to restrict SSH access.
# Find it by running: curl https://ifconfig.me
# Example: admin_ssh_source_cidr = "203.0.113.10/32"
admin_ssh_source_cidr = "*"

opnsense_installer_script_url = "https://raw.githubusercontent.com/HoussemDellai/azure-network-course/refs/heads/main/205_nva_opnsense/scripts/configureopnsense.sh"
