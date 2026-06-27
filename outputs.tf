output "opnsense_public_ip" {
  value       = azurerm_public_ip.opnsense.ip_address
  description = "Public IP of OPNsense — use this to access the web UI at https://<ip>"
}

output "forwarder_private_ip" {
  value       = azurerm_network_interface.forwarder.private_ip_address
  description = "Private IP of the log forwarder VM — enter this in OPNsense syslog settings"
}

output "sentinel_workspace_id" {
  value       = azurerm_log_analytics_workspace.sentinel.workspace_id
  description = "Log Analytics Workspace ID"
}

output "ips_mode" {
  value       = var.enable_ips ? (var.ips_block_mode ? "IPS (inline blocking)" : "IDS (detection only)") : "disabled"
  description = "Suricata IPS/IDS mode configured on OPNsense — verify in UI: Services → Intrusion Detection"
}
