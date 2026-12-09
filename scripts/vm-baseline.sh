#!/bin/bash
# Chunk 03: VM hardening + Docker baseline. Run as root on each VM, idempotent.
# Expects the repo folder vm-baseline/ copied to /tmp/vm-baseline.
#
# Safety: arms a 5-minute rollback (SSH hardening + firewall) before changing them.
# Cancel it after verifying access:  systemctl stop vm-baseline-rollback.timer
set -euo pipefail
SRC=/tmp/vm-baseline
export DEBIAN_FRONTEND=noninteractive
sed -i 's/\r$//' "$SRC"/* "$SRC"/services.d/* 2>/dev/null || true

step() { echo "== $*"; }

step "packages"
apt-get update -qq
apt-get install -y -qq qemu-guest-agent unattended-upgrades nftables ca-certificates curl >/dev/null
systemctl start qemu-guest-agent || true
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
timedatectl set-timezone Europe/Brussels

step "resolved: LLMNR/mDNS off"
install -D -m 644 "$SRC/resolved-10-homelab.conf" /etc/systemd/resolved.conf.d/10-homelab.conf
systemctl restart systemd-resolved

step "arm rollback (5 min)"
if ! systemctl is-active --quiet vm-baseline-rollback.timer; then
    systemd-run --quiet --on-active=300 --unit=vm-baseline-rollback /bin/bash -c \
        'rm -f /etc/ssh/sshd_config.d/10-hardening.conf; systemctl reload ssh; nft delete table inet vmfw'
fi

step "ssh hardening"
getent group sshadmins >/dev/null || groupadd sshadmins
usermod -aG sshadmins labadmin
install -m 644 "$SRC/sshd-10-hardening.conf" /etc/ssh/sshd_config.d/10-hardening.conf
sshd -t
systemctl reload ssh

step "firewall"
install -D -m 644 "$SRC/vmfw.nft" /etc/homelab/vmfw.nft
mkdir -p /etc/homelab/services.d
[ -e /etc/homelab/services.d/00-none.nft ] || install -m 644 "$SRC/services.d/00-none.nft" /etc/homelab/services.d/
install -m 644 "$SRC/nftables.conf" /etc/nftables.conf
nft -c -f /etc/nftables.conf
nft -f /etc/nftables.conf
systemctl enable --quiet --now nftables   # chunk 14: was enable only, so the guard file failed to reload until a reboot

step "docker engine + compose v2 (Docker apt repo)"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
cat > /etc/apt/sources.list.d/docker.sources <<'EOF'
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: trixie
Components: stable
Signed-By: /etc/apt/keyrings/docker.asc
EOF
apt-get update -qq
apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin >/dev/null
install -D -m 644 "$SRC/docker-daemon.json" /etc/docker/daemon.json
systemctl restart docker

step "result"
echo "docker: $(docker version --format '{{.Server.Version}}')  compose: $(docker compose version --short)"
echo "tz: $(timedatectl show -p Timezone --value)  agent: $(systemctl is-active qemu-guest-agent)"
nft list table inet vmfw >/dev/null && echo "firewall: inet vmfw loaded"
echo "rollback timer: $(systemctl is-active vm-baseline-rollback.timer)"
