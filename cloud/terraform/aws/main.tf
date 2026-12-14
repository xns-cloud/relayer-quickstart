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
  ingress {
    description = "S3 over HTTPS"
    from_port   = 9443
    to_port     = 9443
    protocol    = "tcp"
    cidr_blocks = var.s3_cidrs
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "relayer" {
  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.instance_type
  key_name               = aws_key_pair.relayer.key_name
  vpc_security_group_ids = [aws_security_group.relayer.id]
  user_data              = file("${path.module}/../../cloud-init.yaml")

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
}

# A fixed address, so the DNS name you use for HTTPS keeps pointing at the Relayer.
resource "aws_eip" "relayer" {
  instance = aws_instance.relayer.id
  domain   = "vpc"
}

output "public_ip" {
  value = aws_eip.relayer.public_ip
}

output "dashboard_url" {
  value = "http://${aws_eip.relayer.public_ip}:8888"
}
