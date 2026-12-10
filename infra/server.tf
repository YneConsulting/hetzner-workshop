# Only used when create_server = true.
# This is how the server you got before the workshop was made.

locals {
  # Accept either the key itself ("ssh-ed25519 AAAA...") or a path to it.
  ssh_public_key = !var.create_server ? null : startswith(var.ssh_public_key, "ssh-") ? var.ssh_public_key : file(pathexpand(var.ssh_public_key))

  # Server types that can be ordered in our location right now
  available_types = [
    for t in data.hcloud_server_types.all.server_types : t.name
    if anytrue([for l in t.locations : l.name == var.location && l.available])
  ]

  # The first type on our wish list that is available
  server_type = try([for t in var.server_types : t if contains(local.available_types, t)][0], null)
}

# Availability changes from hour to hour, so we ask Hetzner instead of guessing
data "hcloud_server_types" "all" {}

resource "hcloud_ssh_key" "main" {
  count = var.create_server ? 1 : 0

  name       = "workshop-${var.name}"
  public_key = local.ssh_public_key
}

resource "hcloud_server" "main" {
  count = var.create_server ? 1 : 0

  name        = "workshop-${var.name}"
  image       = "ubuntu-24.04"
  server_type = local.server_type
  location    = var.location

  ssh_keys     = [hcloud_ssh_key.main[0].id]
  firewall_ids = [hcloud_firewall.main.id]
  user_data    = file("${path.module}/cloud-init.yaml")

  lifecycle {
    # Keep the type the server was created with, even if availability changes later
    ignore_changes = [server_type]

    precondition {
      condition     = local.server_type != null
      error_message = "None of the server types in var.server_types are available in ${var.location} right now. Try another location (nbg1, fsn1) or add more types."
    }
  }
}
