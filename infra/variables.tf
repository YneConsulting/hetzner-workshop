variable "hcloud_token" {
  description = "API token (read & write) for your own Hetzner Cloud project."
  type        = string
  sensitive   = true
}

variable "name" {
  description = "Your name as a slug, e.g. \"ola\". Used in resource names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "Use only lowercase letters, digits and hyphens."
  }
}

variable "domain" {
  description = "Your own domain, e.g. \"mittdomene.no\"."
  type        = string
}

variable "manage_dns" {
  description = "Create the DNS zone in Hetzner. Set to false if you keep DNS elsewhere and add the records yourself."
  type        = bool
  default     = true
}

variable "create_server" {
  description = "Create a new server instead of using the one named workshop-<name> that already exists in your project."
  type        = bool
  default     = false
}

variable "ssh_public_key" {
  description = "Only when create_server = true. Your public SSH key: either the key itself or a path to the .pub file."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "admin_cidrs" {
  description = "IP ranges allowed to SSH in, e.g. [\"203.0.113.7/32\"]. No default: you must set your own IP."
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0
    error_message = "Add at least one CIDR, normally your own IP followed by /32."
  }
}

variable "coolify_ui_open" {
  description = "Open ports 8000, 6001 and 6002 for the Coolify dashboard. Set to false once Coolify has its own domain."
  type        = bool
  default     = true
}

variable "server_types" {
  description = "Only when create_server = true. Server types in order of preference, cheapest first. The first one available in the location is used."
  type        = list(string)
  default     = ["cx23", "cax11"] # 2 vCPU, 4 GB RAM, about 6 EUR per month
}

variable "location" {
  description = "Only when create_server = true. Hetzner location. hel1 (Helsinki) is closest to Norway."
  type        = string
  default     = "hel1"
}
