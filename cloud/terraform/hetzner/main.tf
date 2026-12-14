# XNS Relayer on Hetzner Cloud (Ubuntu 24.04), set up by ../../cloud-init.yaml.
#
#   export HCLOUD_TOKEN=...      # a read/write API token for your project
#   terraform init
#   terraform apply -var 'ssh_public_key=ssh-ed25519 AAAA...' -var 'admin_cidr=203.0.113.4/32'
#
# Log in as root once the server is up.

terraform {
  required_version = ">= 1.5"
  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.49"
    }
  }
}

variable "ssh_public_key" {
  description = "Public key that can log in to the server."
  type        = string
}

variable "admin_cidr" {
  description = "Address range allowed to reach SSH and the dashboard (8888), for example 203.0.113.4/32."
  type        = string
}

variable "s3_cidrs" {
  description = "Address ranges allowed to reach the HTTPS S3 endpoint (9443)."
  type        = list(string)
  default     = ["0.0.0.0/0", "::/0"]
}

variable "domain" {
  description = "Optional. A name whose DNS A record points at the server. Gives S3 over HTTPS on 443 through Caddy and Let's Encrypt, and opens ports 80 and 443."
  type        = string
  default     = ""
  validation {
    condition     = var.domain == "" || can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+([a-z]{2,}|xn--[a-z0-9-]+)$", var.domain))
    error_message = "domain must be a lower-case host name such as s3.example.com, or empty."
  }
}

variable "server_type" {
  description = "4 GB RAM is the minimum, 8 GB is recommended. Check the current type names in the Hetzner console."
  type        = string
  default     = "cx33"
}

variable "location" {
  type    = string
  default = "nbg1"
}

resource "hcloud_ssh_key" "relayer" {
  name       = "xns-relayer"
  public_key = var.ssh_public_key
}

resource "hcloud_firewall" "relayer" {
  name = "xns-relayer"

  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "22"
    source_ips = [var.admin_cidr]
  }
  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "8888"
    source_ips = [var.admin_cidr]
  }

  # Without a domain: 9443, the Relayer's own HTTPS once a certificate is installed there.
  # With a domain: 80 for the Let's Encrypt challenge (its validators come from many
  # addresses, so it cannot be narrowed) and 443 for S3 through Caddy; not 9443.
  dynamic "rule" {
    for_each = var.domain != "" ? { "80" = ["0.0.0.0/0", "::/0"], "443" = var.s3_cidrs } : { "9443" = var.s3_cidrs }
    content {
      direction  = "in"
      protocol   = "tcp"
      port       = rule.key
      source_ips = rule.value
    }
  }
}

resource "hcloud_server" "relayer" {
  name         = "xns-relayer"
  image        = "ubuntu-24.04"
  server_type  = var.server_type
  location     = var.location
  ssh_keys     = [hcloud_ssh_key.relayer.id]
  firewall_ids = [hcloud_firewall.relayer.id]
  user_data    = replace(file("${path.module}/../../cloud-init.yaml"), "__RELAYER_DOMAIN__", var.domain)

  # The domain is read once, at first boot. Changing it later must not replace the server.
  lifecycle {
    ignore_changes = [user_data]
  }
}

output "public_ip" {
  value = hcloud_server.relayer.ipv4_address
}

output "s3_endpoint" {
  value = var.domain != "" ? "https://${var.domain}" : "none: set domain for an HTTPS endpoint on 443, or use https://<your-domain>:9443 after installing a certificate"
}

output "dashboard_url" {
  value = "http://${hcloud_server.relayer.ipv4_address}:8888"
}
