# XNS Relayer on a Google Compute Engine VM (Ubuntu 24.04), set up by ../../cloud-init.yaml.
#
#   gcloud auth application-default login   # or any other way the Google provider finds credentials
#   terraform init
#   terraform apply -var 'project=my-project' -var 'ssh_public_key=ssh-ed25519 AAAA...' \
#     -var 'admin_cidr=203.0.113.4/32'
#
# Creates its own network and subnet. Log in as "ubuntu" once the VM is up.

terraform {
  required_version = ">= 1.5"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0"
    }
  }
}

variable "project" {
  description = "Google Cloud project ID."
  type        = string
}

variable "ssh_public_key" {
  description = "Public key that can log in to the VM."
  type        = string
}

variable "admin_cidr" {
  description = "IPv4 range allowed to reach SSH and the dashboard (8888), for example 203.0.113.4/32."
  type        = string
}

variable "s3_cidrs" {
  description = "IPv4 ranges allowed to reach the HTTPS S3 endpoint (9443)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "domain" {
  description = "Optional. A name whose DNS A record points at the VM's address. Gives S3 over HTTPS on 443 through Caddy and Let's Encrypt, and opens ports 80 and 443."
  type        = string
  default     = ""
  validation {
    condition     = var.domain == "" || can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+([a-z]{2,}|xn--[a-z0-9-]+)$", var.domain))
    error_message = "domain must be a lower-case host name such as s3.example.com, or empty."
  }
}

variable "machine_type" {
  description = "4 GB RAM is the minimum, 8 GB is recommended."
  type        = string
  default     = "e2-standard-2"
}

variable "disk_gb" {
  type    = number
  default = 50
}

variable "region" {
  type    = string
  default = "us-central1"
}

variable "zone" {
  type    = string
  default = "us-central1-a"
}

provider "google" {
  project = var.project
  region  = var.region
}

resource "google_compute_address" "relayer" {
  name = "xns-relayer"
}

# A dedicated network: the project's "default" network carries a rule that opens SSH
# to the whole internet, which would make admin_cidr meaningless. A custom-mode
# network has no inbound rules except the ones below.
resource "google_compute_network" "relayer" {
  name                    = "xns-relayer"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "relayer" {
  name          = "xns-relayer"
  region        = var.region
  network       = google_compute_network.relayer.id
  ip_cidr_range = "10.10.0.0/24"
}

resource "google_compute_firewall" "admin" {
  name          = "xns-relayer-admin"
  network       = google_compute_network.relayer.name
  source_ranges = [var.admin_cidr]
  target_tags   = ["xns-relayer"]

  allow {
    protocol = "tcp"
    ports    = ["22", "8888"]
  }
}

# Without a domain: 9443, the Relayer's own HTTPS once a certificate is installed there.
# With a domain: 443 for S3 through Caddy; not 9443.
resource "google_compute_firewall" "s3" {
  name          = "xns-relayer-s3"
  network       = google_compute_network.relayer.name
  source_ranges = var.s3_cidrs
  target_tags   = ["xns-relayer"]

  allow {
    protocol = "tcp"
    ports    = var.domain != "" ? ["443"] : ["9443"]
  }
}

# With a domain: 80 for the Let's Encrypt challenge (its validators come from
# many addresses, so it cannot be narrowed).
resource "google_compute_firewall" "acme" {
  count         = var.domain != "" ? 1 : 0
  name          = "xns-relayer-acme"
  network       = google_compute_network.relayer.name
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["xns-relayer"]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}

resource "google_compute_instance" "relayer" {
  name         = "xns-relayer"
  zone         = var.zone
  machine_type = var.machine_type
  tags         = ["xns-relayer"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = var.disk_gb
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.relayer.id
    access_config {
      nat_ip = google_compute_address.relayer.address
    }
  }

  metadata = {
    user-data = replace(file("${path.module}/../../cloud-init.yaml"), "__RELAYER_DOMAIN__", var.domain)
    ssh-keys  = "ubuntu:${var.ssh_public_key}"
  }

  # The domain is read once, at first boot. Changing it later must not replace the VM.
  lifecycle {
    ignore_changes = [metadata["user-data"]]
  }
}

output "public_ip" {
  value = google_compute_address.relayer.address
}

output "s3_endpoint" {
  value = var.domain != "" ? "https://${var.domain}" : "none: set domain for an HTTPS endpoint on 443, or use https://<your-domain>:9443 after installing a certificate"
}

output "dashboard_url" {
  value = "http://${google_compute_address.relayer.address}:8888"
}
