# XNS Relayer on a DigitalOcean Droplet (Ubuntu 24.04), set up by ../../cloud-init.yaml.
#
#   export DIGITALOCEAN_TOKEN=...   # a read/write API token
#   terraform init
#   terraform apply -var 'ssh_public_key=ssh-ed25519 AAAA...' -var 'admin_cidr=203.0.113.4/32'
#
# Log in as root once the Droplet is up.

terraform {
  required_version = ">= 1.5"
  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.43"
    }
  }
}

variable "ssh_public_key" {
  description = "Public key that can log in to the Droplet."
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
  description = "Optional. A name whose DNS A record points at the Droplet. Gives S3 over HTTPS on 443 through Caddy and Let's Encrypt, and opens ports 80 and 443."
  type        = string
  default     = ""
  validation {
    condition     = var.domain == "" || can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+([a-z]{2,}|xn--[a-z0-9-]+)$", var.domain))
    error_message = "domain must be a lower-case host name such as s3.example.com, or empty."
  }
}

variable "size" {
  description = "4 GB RAM is the minimum, 8 GB is recommended."
  type        = string
  default     = "s-4vcpu-8gb"
}

variable "region" {
  type    = string
  default = "nyc3"
}

resource "digitalocean_ssh_key" "relayer" {
  name       = "xns-relayer"
  public_key = var.ssh_public_key
}

resource "digitalocean_droplet" "relayer" {
  name      = "xns-relayer"
  image     = "ubuntu-24-04-x64"
  size      = var.size
  region    = var.region
  ssh_keys  = [digitalocean_ssh_key.relayer.fingerprint]
  user_data = replace(file("${path.module}/../../cloud-init.yaml"), "__RELAYER_DOMAIN__", var.domain)

  # The domain is read once, at first boot. Changing it later must not replace the Droplet.
  lifecycle {
    ignore_changes = [user_data]
  }
}

resource "digitalocean_firewall" "relayer" {
  name        = "xns-relayer"
  droplet_ids = [digitalocean_droplet.relayer.id]

  inbound_rule {
    protocol         = "tcp"
    port_range       = "22"
    source_addresses = [var.admin_cidr]
  }
  inbound_rule {
    protocol         = "tcp"
    port_range       = "8888"
    source_addresses = [var.admin_cidr]
  }

  # Without a domain: 9443, the Relayer's own HTTPS once a certificate is installed there.
  # With a domain: 80 for the Let's Encrypt challenge (its validators come from many
  # addresses, so it cannot be narrowed) and 443 for S3 through Caddy; not 9443.
  dynamic "inbound_rule" {
    for_each = var.domain != "" ? { "80" = ["0.0.0.0/0", "::/0"], "443" = var.s3_cidrs } : { "9443" = var.s3_cidrs }
    content {
      protocol         = "tcp"
      port_range       = inbound_rule.key
      source_addresses = inbound_rule.value
    }
  }

  # Outbound must stay open: the install pulls Docker and the Relayer images.
  outbound_rule {
    protocol              = "tcp"
    port_range            = "1-65535"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }
  outbound_rule {
    protocol              = "udp"
    port_range            = "1-65535"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }
  outbound_rule {
    protocol              = "icmp"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }
}

output "public_ip" {
  value = digitalocean_droplet.relayer.ipv4_address
}

output "s3_endpoint" {
  value = var.domain != "" ? "https://${var.domain}" : "none: set domain for an HTTPS endpoint on 443, or use https://<your-domain>:9443 after installing a certificate"
}

output "dashboard_url" {
  value = "http://${digitalocean_droplet.relayer.ipv4_address}:8888"
}
