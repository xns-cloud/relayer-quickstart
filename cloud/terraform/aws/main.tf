# XNS Relayer on an AWS EC2 instance (Ubuntu 24.04), set up by ../../cloud-init.yaml.
#
#   export AWS_PROFILE=...   # or any other way the AWS provider finds credentials
#   terraform init
#   terraform apply -var 'ssh_public_key=ssh-ed25519 AAAA...' -var 'admin_cidr=203.0.113.4/32'
#
# Uses the default VPC of the region. Log in as "ubuntu" once the instance is up.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

variable "ssh_public_key" {
  description = "Public key that can log in to the instance."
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
  description = "Optional. A name whose DNS A record points at the Elastic IP. Gives S3 over HTTPS on 443 through Caddy and Let's Encrypt, and opens ports 80 and 443."
  type        = string
  default     = ""
  validation {
    condition     = var.domain == "" || can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+([a-z]{2,}|xn--[a-z0-9-]+)$", var.domain))
    error_message = "domain must be a lower-case host name such as s3.example.com, or empty."
  }
}

variable "instance_type" {
  description = "4 GB RAM is the minimum, 8 GB is recommended."
  type        = string
  default     = "t3.large"
}

variable "disk_gb" {
  type    = number
  default = 50
}

variable "region" {
  type    = string
  default = "us-east-1"
}

provider "aws" {
  region = var.region
}

# Canonical's published pointer to the current Ubuntu 24.04 image.
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

data "aws_vpc" "default" {
  default = true
}

resource "aws_key_pair" "relayer" {
  key_name   = "xns-relayer"
  public_key = var.ssh_public_key
}

resource "aws_security_group" "relayer" {
  name        = "xns-relayer"
  description = "XNS Relayer: SSH and dashboard from the admin range, HTTPS S3 from s3_cidrs"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }
  ingress {
    description = "Relayer dashboard"
    from_port   = 8888
    to_port     = 8888
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  # Without a domain: 9443, the Relayer's own HTTPS once a certificate is installed there.
  # With a domain: 80 for the Let's Encrypt challenge (its validators come from many
  # addresses, so it cannot be narrowed) and 443 for S3 through Caddy; not 9443.
  dynamic "ingress" {
    for_each = var.domain != "" ? { "80" = ["0.0.0.0/0"], "443" = var.s3_cidrs } : { "9443" = var.s3_cidrs }
    content {
      description = "HTTPS (port ${ingress.key})"
      from_port   = tonumber(ingress.key)
      to_port     = tonumber(ingress.key)
      protocol    = "tcp"
      cidr_blocks = ingress.value
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "relayer" {
  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = var.instance_type
  key_name               = aws_key_pair.relayer.key_name
  vpc_security_group_ids = [aws_security_group.relayer.id]
  user_data              = replace(file("${path.module}/../../cloud-init.yaml"), "__RELAYER_DOMAIN__", var.domain)

  root_block_device {
    volume_type = "gp3"
    volume_size = var.disk_gb
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name = "xns-relayer"
  }

  # The image pointer moves with every new Ubuntu build and the domain is read once, at
  # first boot. Neither may replace the instance (and its data) on a later apply.
  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

# A fixed address, so the DNS name you use for HTTPS keeps pointing at the Relayer.
resource "aws_eip" "relayer" {
  instance = aws_instance.relayer.id
  domain   = "vpc"
}

output "public_ip" {
  value = aws_eip.relayer.public_ip
}

output "s3_endpoint" {
  value = var.domain != "" ? "https://${var.domain}" : "none: set domain for an HTTPS endpoint on 443, or use https://<your-domain>:9443 after installing a certificate"
}

output "dashboard_url" {
  value = "http://${aws_eip.relayer.public_ip}:8888"
}
