#!/usr/bin/env bash
# Install runtime dependencies into the AMI.
# Keep this lean - only what every instance in the fleet needs.
set -euo pipefail
echo "[install-deps] Installing runtime packages"

sudo dnf install -y \
  python3 \
  python3-pip \
  awscli \
  jq \
  htop \
  sysstat \
  tcpdump \
  strace \
  lsof \
  net-tools \
  bind-utils

# Amazon SSM Agent (required for Session Manager - no bastion host needed)
sudo dnf install -y amazon-ssm-agent
sudo systemctl enable amazon-ssm-agent

# AWS CloudWatch agent
sudo dnf install -y amazon-cloudwatch-agent

echo "[install-deps] Done"
