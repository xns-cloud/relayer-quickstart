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
  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "9443"
    source_ips = var.s3_cidrs
  }
}

resource "hcloud_server" "relayer" {
  name         = "xns-relayer"
  image        = "ubuntu-24.04"
  server_type  = var.server_type
  location     = var.location
  ssh_keys     = [hcloud_ssh_key.relayer.id]
  firewall_ids = [hcloud_firewall.relayer.id]
  user_data    = file("${path.module}/../../cloud-init.yaml")
}

output "public_ip" {
  value = hcloud_server.relayer.ipv4_address
}

output "dashboard_url" {
  value = "http://${hcloud_server.relayer.ipv4_address}:8888"
}
