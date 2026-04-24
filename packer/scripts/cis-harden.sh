#!/usr/bin/env bash
# CIS RHEL 9 Level 1 hardening script
# Reference: CIS Red Hat Enterprise Linux 9 Benchmark v1.0.0
# Runs inside the Packer build instance before AMI is snapshotted.
#
# Controls covered:
#   1.x  Filesystem configuration
#   2.x  Services
#   3.x  Network configuration
#   4.x  Logging and auditing
#   5.x  Access, authentication, and authorization
#   6.x  System maintenance

set -euo pipefail
echo "[cis-harden] Starting CIS Level 1 hardening"

# -------------------------------------------------------------------------
# 1. Filesystem configuration
# -------------------------------------------------------------------------
echo "[cis-harden] 1.x Filesystem"

# 1.1.1 Disable unused filesystems
DISABLED_FS=(cramfs freevxfs jffs2 hfs hfsplus squashfs udf)
for fs in "${DISABLED_FS[@]}"; do
  echo "install ${fs} /bin/true" | sudo tee "/etc/modprobe.d/${fs}.conf" > /dev/null
done

# -------------------------------------------------------------------------
# 2. Disable unused services
# -------------------------------------------------------------------------
echo "[cis-harden] 2.x Services"

UNUSED_SERVICES=(
  cups avahi-daemon nfs-server rpcbind named vsftpd httpd dovecot smb squid snmpd
  rsyncd nis
)
for svc in "${UNUSED_SERVICES[@]}"; do
  if systemctl list-unit-files "${svc}.service" &>/dev/null; then
    sudo systemctl disable --now "${svc}.service" 2>/dev/null || true
    sudo systemctl mask "${svc}.service" 2>/dev/null || true
  fi
done

# -------------------------------------------------------------------------
# 3. Network configuration
# -------------------------------------------------------------------------
echo "[cis-harden] 3.x Network"

# Disable IP forwarding (not a router)
sudo sysctl -w net.ipv4.ip_forward=0
sudo sysctl -w net.ipv6.conf.all.forwarding=0

# Disable packet redirects
sudo sysctl -w net.ipv4.conf.all.send_redirects=0
sudo sysctl -w net.ipv4.conf.default.send_redirects=0

# Harden TCP
sudo sysctl -w net.ipv4.conf.all.accept_source_route=0
sudo sysctl -w net.ipv4.conf.all.accept_redirects=0
sudo sysctl -w net.ipv4.conf.all.secure_redirects=0
sudo sysctl -w net.ipv4.conf.all.log_martians=1
sudo sysctl -w net.ipv4.conf.default.log_martians=1
sudo sysctl -w net.ipv4.icmp_echo_ignore_broadcasts=1
sudo sysctl -w net.ipv4.icmp_ignore_bogus_error_responses=1
sudo sysctl -w net.ipv4.conf.all.rp_filter=1
sudo sysctl -w net.ipv4.tcp_syncookies=1

# Persist sysctl settings
cat <<'EOF' | sudo tee /etc/sysctl.d/99-cis-hardening.conf
net.ipv4.ip_forward = 0
net.ipv6.conf.all.forwarding = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.tcp_syncookies = 1
kernel.randomize_va_space = 2
fs.suid_dumpable = 0
EOF

# -------------------------------------------------------------------------
# 4. Logging and auditing
# -------------------------------------------------------------------------
echo "[cis-harden] 4.x Logging"

# Enable and configure auditd
sudo systemctl enable auditd

# Audit rules for sensitive operations
cat <<'EOF' | sudo tee /etc/audit/rules.d/99-cis.rules
# Login/logout events
-w /var/log/lastlog -p wa -k logins
-w /var/run/faillock/ -p wa -k logins

# Sudoers changes
-w /etc/sudoers -p wa -k scope
-w /etc/sudoers.d/ -p wa -k scope

# Privileged command execution
-a always,exit -F path=/usr/bin/sudo -F perm=x -F auid>=1000 -F auid!=unset -k privileged

# File deletion
-a always,exit -F arch=b64 -S unlink -S unlinkat -S rename -S renameat -F auid>=1000 -F auid!=unset -k delete

# Kernel module loading
-w /sbin/insmod -p x -k modules
-w /sbin/rmmod -p x -k modules
-w /sbin/modprobe -p x -k modules
-a always,exit -F arch=b64 -S init_module -S delete_module -k modules

# Date/time changes
-a always,exit -F arch=b64 -S adjtimex -S settimeofday -k time-change
-a always,exit -F arch=b64 -S clock_settime -k time-change
-w /etc/localtime -p wa -k time-change

# User/group changes
-w /etc/group -p wa -k identity
-w /etc/passwd -p wa -k identity
-w /etc/gshadow -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/security/opasswd -p wa -k identity

# Make audit config immutable (requires reboot to change)
-e 2
EOF

# Configure rsyslog to forward to SIEM (endpoint filled at launch via user-data)
sudo systemctl enable rsyslog

# -------------------------------------------------------------------------
# 5. Access, authentication, and authorization
# -------------------------------------------------------------------------
echo "[cis-harden] 5.x Access"

# SSH hardening
cat <<'EOF' | sudo tee /etc/ssh/sshd_config.d/99-cis.conf
Protocol 2
PermitRootLogin no
PasswordAuthentication no
PermitEmptyPasswords no
X11Forwarding no
MaxAuthTries 4
IgnoreRhosts yes
HostbasedAuthentication no
PermitUserEnvironment no
ClientAliveInterval 300
ClientAliveCountMax 0
LoginGraceTime 60
Banner /etc/issue.net
AllowTcpForwarding no
TCPKeepAlive no
Compression no
AllowAgentForwarding no
MaxSessions 4
Ciphers aes128-ctr,aes192-ctr,aes256-ctr,aes128-gcm@openssh.com,aes256-gcm@openssh.com
MACs hmac-sha2-256,hmac-sha2-512,hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com
KexAlgorithms curve25519-sha256,curve25519-sha256@libssh.org,diffie-hellman-group14-sha256,diffie-hellman-group16-sha512,diffie-hellman-group18-sha512,ecdh-sha2-nistp521,ecdh-sha2-nistp384,ecdh-sha2-nistp256
EOF

# Legal banner
cat <<'EOF' | sudo tee /etc/issue.net
Authorized use only. All activity may be monitored and reported.
EOF

# Password policy
sudo authconfig --passalgo=sha512 --update 2>/dev/null || true

# Account lockout (PAM)
cat <<'EOF' | sudo tee /etc/security/faillock.conf
deny = 5
unlock_time = 900
fail_interval = 900
EOF

# -------------------------------------------------------------------------
# 6. System maintenance
# -------------------------------------------------------------------------
echo "[cis-harden] 6.x System maintenance"

# Permissions on key files
sudo chmod 644 /etc/passwd
sudo chmod 000 /etc/shadow
sudo chmod 000 /etc/gshadow
sudo chmod 644 /etc/group

# Remove world-writable files in /tmp
sudo chmod 1777 /tmp

# Enable automatic security updates
cat <<'EOF' | sudo tee /etc/dnf/automatic.conf
[commands]
upgrade_type = security
apply_updates = yes
download_updates = yes
EOF
sudo systemctl enable dnf-automatic.timer

echo "[cis-harden] Hardening complete"
