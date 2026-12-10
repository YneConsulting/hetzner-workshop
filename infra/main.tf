resource "hcloud_firewall" "main" {
  name = "workshop-${var.name}"

  # SSH: only from your own IP
  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "22"
    source_ips = var.admin_cidrs
  }

  # HTTP: needed for Let's Encrypt and redirect to HTTPS
  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "80"
    source_ips = ["0.0.0.0/0", "::/0"]
  }

  # HTTPS: your apps
  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "443"
    source_ips = ["0.0.0.0/0", "::/0"]
  }

  # Coolify dashboard (8000), realtime (6001) and terminal (6002).
  # Only needed until Coolify is reachable on its own domain.
  dynamic "rule" {
    for_each = var.coolify_ui_open ? ["8000", "6001", "6002"] : []

    content {
      direction  = "in"
      protocol   = "tcp"
      port       = rule.value
      source_ips = ["0.0.0.0/0", "::/0"]
    }
  }
}

# --- Default: use the server that was created for you before the workshop ---

data "hcloud_server" "existing" {
  count = var.create_server ? 0 : 1

  name = "workshop-${var.name}"
}

resource "hcloud_firewall_attachment" "existing" {
  count = var.create_server ? 0 : 1

  firewall_id = hcloud_firewall.main.id
  server_ids  = [data.hcloud_server.existing[0].id]
}

locals {
  # The rest of the code (dns.tf, outputs.tf) does not care where the server came from
  server = var.create_server ? {
    ipv4 = hcloud_server.main[0].ipv4_address
    ipv6 = hcloud_server.main[0].ipv6_address
    type = hcloud_server.main[0].server_type
    } : {
    ipv4 = data.hcloud_server.existing[0].ipv4_address
    ipv6 = data.hcloud_server.existing[0].ipv6_address
    type = data.hcloud_server.existing[0].server_type
  }
}
