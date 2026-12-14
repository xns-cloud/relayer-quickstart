# XNS Relayer on a Google Compute Engine VM (Ubuntu 24.04), set up by ../../cloud-init.yaml.
#
#   gcloud auth application-default login   # or any other way the Google provider finds credentials
#   terraform init
#   terraform apply -var 'project=my-project' -var 'ssh_public_key=ssh-ed25519 AAAA...' \
#     -var 'admin_cidr=203.0.113.4/32'
#
# Uses the project's "default" network. Log in as "ubuntu" once the VM is up.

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

resource "google_compute_firewall" "admin" {
  name          = "xns-relayer-admin"
  network       = "default"
  source_ranges = [var.admin_cidr]
  target_tags   = ["xns-relayer"]

  allow {
    protocol = "tcp"
    ports    = ["22", "8888"]
  }
}

resource "google_compute_firewall" "s3" {
  name          = "xns-relayer-s3"
  network       = "default"
  source_ranges = var.s3_cidrs
  target_tags   = ["xns-relayer"]

  allow {
    protocol = "tcp"
    ports    = ["9443"]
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
    network = "default"
    access_config {
      nat_ip = google_compute_address.relayer.address
    }
  }

  metadata = {
    user-data = file("${path.module}/../../cloud-init.yaml")
    ssh-keys  = "ubuntu:${var.ssh_public_key}"
  }
}

output "public_ip" {
  value = google_compute_address.relayer.address
}

output "dashboard_url" {
  value = "http://${google_compute_address.relayer.address}:8888"
}
