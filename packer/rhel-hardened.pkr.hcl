packer {
  required_version = ">= 1.10.0"
  required_plugins {
    amazon = {
      version = ">= 1.3.0"
      source  = "github.com/hashicorp/amazon"
    }
  }
}

# -------------------------------------------------------------------------
# Variables
# -------------------------------------------------------------------------
variable "region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region to build the AMI in"
}

variable "instance_type" {
  type        = string
  default     = "t3.medium"
  description = "Instance type for the build server"
}

variable "ami_name_prefix" {
  type        = string
  default     = "hardened-rhel9"
  description = "Prefix for the AMI name"
}

variable "publish" {
  type        = bool
  default     = true
  description = "Set false to skip AMI creation during local testing"
}

variable "git_sha" {
  type        = string
  default     = "local"
  description = "Git SHA injected by CI"
}

# -------------------------------------------------------------------------
# Locals
# -------------------------------------------------------------------------
locals {
  timestamp = regex_replace(timestamp(), "[: TZ]", "")
  ami_name  = "${var.ami_name_prefix}-${local.timestamp}-${substr(var.git_sha, 0, 7)}"
}

# -------------------------------------------------------------------------
# Source: Amazon EBS builder
# -------------------------------------------------------------------------
source "amazon-ebs" "rhel9" {
  region        = var.region
  instance_type = var.instance_type
  ami_name      = local.ami_name
  skip_create_ami = !var.publish

  # Pull the latest official RHEL 9 AMI from AWS
  source_ami_filter {
    filters = {
      name                = "RHEL-9*GA*"
      root-device-type    = "ebs"
      virtualization-type = "hvm"
      architecture        = "x86_64"
    }
    most_recent = true
    owners      = ["309956199498"] # Red Hat's official AWS account ID
  }

  communicator  = "ssh"
  ssh_username  = "ec2-user"

  # IMDSv2 required - blocks SSRF-based metadata theft
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Encrypted root volume
  launch_block_device_mappings {
    device_name           = "/dev/xvda"
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  # Tags applied to the AMI and its snapshot
  tags = {
    Name          = local.ami_name
    Base          = "RHEL9"
    BuildDate     = local.timestamp
    GitSHA        = var.git_sha
    CISLevel      = "1"
    ManagedBy     = "packer"
    Repository    = "github.com/akhiladarsh/immutable-infra-aws"
  }

  snapshot_tags = {
    Name      = local.ami_name
    GitSHA    = var.git_sha
    ManagedBy = "packer"
  }
}

# -------------------------------------------------------------------------
# Build: provisioning steps run inside the build instance
# -------------------------------------------------------------------------
build {
  name    = "hardened-rhel9"
  sources = ["source.amazon-ebs.rhel9"]

  # Step 1: Update all packages first
  provisioner "shell" {
    inline = [
      "sudo dnf update -y --security",
      "sudo dnf install -y dnf-automatic auditd aide curl wget unzip"
    ]
  }

  # Step 2: Copy config files
  provisioner "file" {
    source      = "packer/files/"
    destination = "/tmp/packer-files/"
  }

  # Step 3: CIS Level 1 hardening
  provisioner "shell" {
    script = "packer/scripts/cis-harden.sh"
    environment_vars = [
      "PACKER_BUILD=true"
    ]
  }

  # Step 4: Application dependencies and runtime setup
  provisioner "shell" {
    script = "packer/scripts/install-deps.sh"
  }

  # Step 5: Final cleanup (remove build artifacts, SSH keys, temp files)
  provisioner "shell" {
    script = "packer/scripts/cleanup.sh"
  }

  # Manifest records the AMI ID and is uploaded by CI as a build artifact
  post-processor "manifest" {
    output     = "packer-manifest.json"
    strip_path = true
  }
}
