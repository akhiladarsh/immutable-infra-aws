#!/usr/bin/env bash
# Runs once on first boot of every instance.
# The AMI is already hardened. This script only handles instance-specific
# configuration that cannot be baked in (log group names, env tags).
set -euo pipefail

# Start CloudWatch agent with the baked-in config
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-agent.json \
  -s

# Start SSM agent
systemctl start amazon-ssm-agent
systemctl enable amazon-ssm-agent

echo "Instance initialised. Environment: ${environment}"
