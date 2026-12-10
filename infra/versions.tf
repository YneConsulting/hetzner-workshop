terraform {
  required_version = ">= 1.8"

  required_providers {
    hcloud = {
      source = "hetznercloud/hcloud"
      # hcloud_zone and hcloud_zone_rrset are generally available from 1.56.
      version = "~> 1.71.0"
    }
  }
}

provider "hcloud" {
  token = var.hcloud_token
}
