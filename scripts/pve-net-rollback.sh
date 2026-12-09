#!/bin/bash
# Dead-man switch for B3: restore the original network config if not cancelled in time.
exec > /root/net-rollback.log 2>&1
set -x
cp /root/interfaces.bak /etc/network/interfaces
cp /root/hosts.bak /etc/hosts
rm -f /etc/sysctl.d/99-homelab-forward.conf
sysctl -w net.ipv4.ip_forward=0
ifreload -a
sleep 5
systemctl restart pve-cluster pvedaemon pveproxy
echo ROLLBACK-DONE
