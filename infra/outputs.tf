output "server_ip" {
  description = "Public IPv4 address of the server."
  value       = local.server.ipv4
}

output "server_type" {
  description = "The server type in use."
  value       = local.server.type
}

output "coolify_url" {
  description = "Coolify dashboard, available a few minutes after the server is created."
  value       = "http://${local.server.ipv4}:8000"
}

output "app_url_example" {
  description = "Suggested domain for the app in Coolify."
  value       = "https://app.${var.domain}"
}

output "nameservers" {
  description = "Set these as nameservers for the domain at your registrar."
  value       = var.manage_dns ? hcloud_zone.main[0].authoritative_nameservers.assigned : []
}
