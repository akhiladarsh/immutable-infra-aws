"""
Testinfra tests for the hardened RHEL AMI.
Run these against a running instance launched from the built AMI
before promoting to production.

Usage:
  pip install pytest testinfra
  pytest tests/test_ami.py --hosts="ssh://ec2-user@<instance-ip>"
"""

import pytest


# -------------------------------------------------------------------------
# CIS hardening checks
# -------------------------------------------------------------------------

def test_cramfs_disabled(host):
    """CIS 1.1.1.1 - cramfs filesystem should not be loadable."""
    cmd = host.run("modprobe --dry-run cramfs 2>&1")
    assert "ERROR: could not insert" in cmd.stdout or cmd.rc != 0


def test_root_login_disabled(host):
    """SSH root login must be disabled."""
    sshd_config = host.file("/etc/ssh/sshd_config.d/99-cis.conf")
    assert sshd_config.exists
    assert "PermitRootLogin no" in sshd_config.content_string


def test_password_auth_disabled(host):
    """SSH password authentication must be disabled."""
    sshd_config = host.file("/etc/ssh/sshd_config.d/99-cis.conf")
    assert "PasswordAuthentication no" in sshd_config.content_string


def test_auditd_running(host):
    """auditd must be running."""
    auditd = host.service("auditd")
    assert auditd.is_running
    assert auditd.is_enabled


def test_ssm_agent_running(host):
    """SSM agent must be running (no SSH needed)."""
    ssm = host.service("amazon-ssm-agent")
    assert ssm.is_running
    assert ssm.is_enabled


def test_cloudwatch_agent_installed(host):
    """CloudWatch agent must be installed."""
    agent = host.file("/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent")
    assert agent.exists
    assert agent.is_executable


def test_ip_forwarding_disabled(host):
    """IP forwarding must be off - this is not a router."""
    result = host.run("sysctl net.ipv4.ip_forward")
    assert "net.ipv4.ip_forward = 0" in result.stdout


def test_audit_rules_immutable(host):
    """Audit rules must be immutable (-e 2)."""
    rules = host.file("/etc/audit/rules.d/99-cis.rules")
    assert rules.exists
    assert "-e 2" in rules.content_string


def test_passwd_permissions(host):
    """CIS 6.1.2 - /etc/passwd must be 644."""
    passwd = host.file("/etc/passwd")
    assert passwd.mode == 0o644


def test_shadow_permissions(host):
    """CIS 6.1.3 - /etc/shadow must be 000."""
    shadow = host.file("/etc/shadow")
    assert shadow.mode == 0o000


def test_no_world_writable_files_in_tmp(host):
    """Sticky bit must be set on /tmp."""
    tmp = host.file("/tmp")
    assert oct(tmp.mode) == "0o1777"


def test_dnf_automatic_enabled(host):
    """Automatic security updates must be enabled."""
    timer = host.service("dnf-automatic.timer")
    assert timer.is_enabled


def test_no_root_ssh_keys(host):
    """No SSH authorized_keys should remain in root's home."""
    root_keys = host.file("/root/.ssh/authorized_keys")
    assert not root_keys.exists


def test_sysctl_hardening_file(host):
    """CIS sysctl file must exist."""
    sysctl_file = host.file("/etc/sysctl.d/99-cis-hardening.conf")
    assert sysctl_file.exists
    assert "net.ipv4.tcp_syncookies = 1" in sysctl_file.content_string


def test_unused_services_disabled(host):
    """Key unused services must be masked."""
    for service in ["cups", "avahi-daemon", "vsftpd"]:
        svc = host.service(service)
        assert not svc.is_enabled, f"{service} should not be enabled"
