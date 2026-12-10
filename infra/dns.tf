locals {
  # "@" is the domain itself, "*" matches every subdomain (app, coolify, ...).
  dns_names = var.manage_dns ? toset(["@", "*"]) : toset([])
}

resource "hcloud_zone" "main" {
  count = var.manage_dns ? 1 : 0

  name = var.domain
  mode = "primary"
  ttl  = 300
}

resource "hcloud_zone_rrset" "ipv4" {
  for_each = local.dns_names

  zone    = hcloud_zone.main[0].name
  name    = each.value
  type    = "A"
  records = [{ value = local.server.ipv4 }]
}

resource "hcloud_zone_rrset" "ipv6" {
  for_each = local.dns_names

  zone    = hcloud_zone.main[0].name
  name    = each.value
  type    = "AAAA"
  records = [{ value = local.server.ipv6 }]
}
