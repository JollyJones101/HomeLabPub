#!/bin/bash
# Chunk 01 B3: switch vmbr0 to DHCP, add vmbr1, map hostname to 10.27.0.1, enable forwarding.
exec > /root/net-apply.log 2>&1
set -x
install -m 644 /root/interfaces /etc/network/interfaces
sed -i 's/^192\.168\.0\.231\s\+pve\.home\.arpa\s\+pve$/10.27.0.1 pve.home.arpa pve/' /etc/hosts
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-homelab-forward.conf
sysctl --system >/dev/null
ifreload -a
sleep 10
systemctl restart pve-cluster pvedaemon pveproxy
ip -br addr
ip route
grep pve /etc/hosts
echo APPLY-DONE
