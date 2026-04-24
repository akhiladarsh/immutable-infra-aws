#!/usr/bin/env bash
# Final cleanup before AMI snapshot.
# Removes build artifacts, temp files, SSH host keys, and shell history
# so every launched instance starts from a clean state.
set -euo pipefail
echo "[cleanup] Running final cleanup"

# Remove SSH host keys (regenerated on first boot)
sudo rm -f /etc/ssh/ssh_host_*
sudo rm -f /root/.ssh/authorized_keys
sudo rm -f /home/ec2-user/.ssh/authorized_keys

# Remove Packer temp files
sudo rm -rf /tmp/packer-files/
sudo rm -rf /tmp/packer-*

# Clear shell history
sudo rm -f /root/.bash_history
sudo rm -f /home/ec2-user/.bash_history
history -c

# Remove cloud-init data so it reruns on first boot
sudo rm -rf /var/lib/cloud/instances/
sudo rm -rf /var/lib/cloud/instance

# Clear dnf cache
sudo dnf clean all

# Remove leftover logs (will be regenerated on launch)
sudo find /var/log -type f -exec truncate --size=0 {} \;

echo "[cleanup] Done - AMI is ready for snapshot"
