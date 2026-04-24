# Immutable Infrastructure with Packer and AWS AMIs

Automated pipeline that builds hardened Amazon Machine Images with Packer, publishes them to AWS, and deploys them via Terraform Auto Scaling Groups. Servers are never modified after launch. When a change is needed, a new AMI is built and instances are replaced.

![CI](https://github.com/akhiladarsh/immutable-infra-aws/actions/workflows/build.yml/badge.svg)

## Why immutable infrastructure

The alternative is mutable: you launch a server, then SSH in and change things over time. After six months, no two servers in the fleet are identical. You cannot reproduce them. Rollback means guessing what changed. In a regulated environment this is not just inconvenient, it is an audit finding.

Immutable infrastructure fixes this. Every instance comes from a known, versioned, tested AMI. Rollback is switching the Launch Template back to the previous AMI ID. The fleet is always reproducible from Git.

## How it works

```
Code push to main
      |
GitHub Actions: Packer build
      |
      +-- CIS hardening scripts run inside the AMI
      +-- Trivy scans the build for CVEs
      +-- AMI published to AWS with version tag
      |
Terraform applies Launch Template with new AMI ID
      |
Auto Scaling Group replaces instances (rolling)
      |
Old instances terminated
```

## Repository layout

```
packer/
  rhel-hardened.pkr.hcl     Packer template (HCL2)
  scripts/                  Hardening and provisioning scripts
  files/                    Config files baked into the AMI

terraform/
  modules/asg/              Reusable ASG + Launch Template module
  envs/dev/                 Dev environment wiring
  envs/prod/                Prod environment wiring

.github/workflows/
  build.yml                 CI: build AMI, scan, publish
  destroy.yml               Manual teardown workflow

tests/
  test_ami.py               Testinfra tests run against the built AMI

docs/
  design.md                 Design decisions
```

## Security controls baked into every AMI

| Control | Implementation |
|---|---|
| CIS Level 1 hardening | `scripts/cis-harden.sh` |
| No root SSH | `PermitRootLogin no` in sshd_config |
| SSH key only | `PasswordAuthentication no` |
| Unnecessary services disabled | systemd units masked |
| Audit daemon | auditd installed and configured |
| Automatic security updates | dnf-automatic enabled |
| Trivy scan | Runs against finished AMI before publish |

## Running locally

```bash
# Prerequisites: Packer >= 1.10, AWS credentials configured

# Validate template
packer validate packer/rhel-hardened.pkr.hcl

# Build (dry run with -var publish=false to skip AMI creation)
packer build \
  -var "region=us-east-1" \
  -var "instance_type=t3.medium" \
  packer/rhel-hardened.pkr.hcl

# Deploy with Terraform
cd terraform/envs/dev
terraform init
terraform plan
terraform apply
```

## Deploying a change

1. Edit a hardening script or config file
2. Push to `main`
3. CI builds a new AMI, tags it with the git SHA
4. Terraform detects the new AMI ID, updates the Launch Template
5. ASG replaces instances with a rolling update
6. Old instances are terminated

No SSH. No manual changes. Every production instance matches what is in Git.

## Author

Akhil Adarsh Suryapagula. Senior Platform Engineer, 8 years AWS. Open to Cloud Security and DevSecOps roles in Germany, Netherlands, Ireland, Sweden, and remote.

- [akhiladarsh.com](https://akhiladarsh.com)
- [linkedin.com/in/akhiladarsh](https://linkedin.com/in/akhiladarsh)
