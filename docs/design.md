# Design Decisions

## Why Packer over other approaches

Three common ways to produce a golden AMI:

1. Launch a base AMI, SSH in, run scripts manually, create an image snapshot
2. Use AWS Image Builder with a pipeline
3. Packer

Option 1 is not reproducible. Every manual run drifts. You cannot review it in a PR.

Option 2 works but ties you to the AWS console. The pipeline lives outside your source control.

Packer is code. The template lives in Git. Every AMI build is a git commit. Changes go through PR review. Rollback is `git revert`.

## Why RHEL over Amazon Linux 2023

Amazon Linux 2023 is perfectly valid for most workloads. RHEL is preferred in regulated environments because:

- CIS benchmarks for RHEL are well-established and auditor-familiar
- RHEL has a 10-year support lifecycle (predictable for compliance planning)
- Package versions in RHEL are more conservative, fewer surprise upgrades
- Many enterprise security teams have RHEL-specific runbooks

The hardening scripts in this repo target CIS RHEL 9 Benchmark v1.0.0.

## Why no SSH in production

Every instance in the fleet uses SSM Session Manager for access. No SSH port open, no bastion host, no key rotation problem.

The security group has no inbound rules on port 22. The only inbound traffic is from the load balancer on the application port.

Consequences:
- Audit log of every session lives in CloudTrail automatically
- No SSH key sprawl
- No "I forgot which key goes to which server" problems
- Session recording can be enabled in SSM if required

## IMDSv2

Every Launch Template enforces `http_tokens = required`. This blocks SSRF-based metadata theft - an attacker who can make HTTP requests from inside the application cannot reach `169.254.169.254` without the session token that IMDSv1 exposes by default.

This has been a known attack vector since 2019 (Capital One breach). It should be required everywhere.

## Terraform for the ASG, Packer for the AMI

These two tools have a clean boundary:

- Packer owns everything inside the AMI: packages, config, hardening
- Terraform owns everything outside: ASG, security groups, IAM, Load Balancer

The Terraform `data.aws_ami` block always queries for the most recent AMI matching the tag filter. When the Packer pipeline publishes a new AMI, the next `terraform apply` picks it up automatically and triggers a rolling instance refresh.

No manual AMI ID management needed.

## Instance refresh vs blue/green

This repo uses ASG rolling instance refresh. Pros:
- Simpler: one ASG, no traffic switching
- Cheaper: no duplicate fleet during deployment

Blue/green is better when:
- You need zero-downtime testing of the new AMI before full cutover
- Rollback needs to be instant (just point DNS back)

For most workloads, rolling refresh with `min_healthy_percentage = 90` is sufficient.
