#!/usr/bin/env bash
# Switch the Proxmox host's location profile (ADR-0006).
# Installed as /usr/local/sbin/pve-profile.
#
#   pve-profile home       forward 80,443,53 -> edge01, 25565 -> game01; management still only via Tailscale
#   pve-profile home-mgmt  home + SSH/web UI on vmbr0 for every LAN device: break-glass only, from the
#                          laptop console when Tailscale is broken; switch back to "home" afterwards
#   pve-profile away       management only via Tailscale, no forwards (boot default)
#   pve-profile status     show the active profile, outer address and overlap check
#
# The profile is not persistent: every boot starts in "away" (risk R-16).
# Since chunk 13 "home" no longer opens management on vmbr0: SEC-01 showed that any home-network
# device reached the Proxmox UI and SSH (incident report, R-35).
set -euo pipefail

TABLE="inet homelab"
WAN="vmbr0"
LAB_NET="10.27.0.0/24"
LAB_GW="10.27.0.1"
EDGE="10.27.0.21"
GAME="10.27.0.23"

ip2int() { local IFS=.; read -r a b c d <<<"$1"; echo $(( (a << 24) | (b << 16) | (c << 8) | d )); }

# in_net IP CIDR -> true if IP lies inside CIDR
in_net() {
    local net=${2%/*} len=${2#*/}
    local mask=$(( len == 0 ? 0 : (0xFFFFFFFF << (32 - len)) & 0xFFFFFFFF ))
    (( ($(ip2int "$1") & mask) == ($(ip2int "$net") & mask) ))
}

outer_cidrs() { ip -4 -o addr show dev "$WAN" | awk '{print $4}'; }

check_overlap() {
    local cidr ok=0
    for cidr in $(outer_cidrs); do
        if in_net "$LAB_GW" "$cidr" || in_net "${cidr%/*}" "$LAB_NET"; then
            echo "ERROR: outer network $cidr overlaps lab network $LAB_NET" >&2
            ok=1
        fi
    done
    return $ok
}

require_table() {
    nft list table $TABLE >/dev/null 2>&1 || {
        echo "ERROR: table $TABLE not loaded; run: nft -f /etc/nftables.conf" >&2
        exit 1
    }
}

set_away() {
    nft -f - <<EOF
flush set $TABLE mgmt_ifaces
add element $TABLE mgmt_ifaces { "tailscale0" }
flush map $TABLE fwd_tcp
flush map $TABLE fwd_udp
EOF
    echo "profile: away (management via Tailscale only, no forwards)"
}

set_home() {
    check_overlap || { echo "refusing to enable home profile" >&2; exit 1; }
    set_away >/dev/null
    nft -f - <<EOF
add element $TABLE fwd_tcp { 80 : $EDGE, 443 : $EDGE, 53 : $EDGE, 25565 : $GAME }
add element $TABLE fwd_udp { 53 : $EDGE }
EOF
    echo "profile: home (forwards 80/443/53 -> $EDGE, 25565 -> $GAME; management via Tailscale only)"
}

set_home_mgmt() {
    set_home >/dev/null
    nft add element $TABLE mgmt_ifaces "{ \"$WAN\" }"
    echo "profile: home-mgmt (BREAK-GLASS: SSH + web UI open to every device on $WAN; run 'pve-profile home' when done)"
}

status() {
    local mgmt=no fwd=no
    nft list set $TABLE mgmt_ifaces 2>/dev/null | grep -q "\"$WAN\"" && mgmt=yes
    nft list map $TABLE fwd_tcp 2>/dev/null | grep -q "elements" && fwd=yes
    case "$fwd/$mgmt" in
        yes/no)  echo "profile: home" ;;
        yes/yes) echo "profile: home-mgmt (BREAK-GLASS, management open on $WAN)" ;;
        no/no)   echo "profile: away" ;;
        *)       echo "profile: unknown (management on $WAN without forwards)" ;;
    esac
    echo "outer address(es): $(outer_cidrs | tr '\n' ' ')"
    if check_overlap; then echo "overlap check: ok"; fi
    nft list map $TABLE fwd_tcp | sed -n '/elements/,/}/p'
}

[[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }
require_table
case "${1:-status}" in
    home)      set_home ;;
    home-mgmt) set_home_mgmt ;;
    away)      set_away ;;
    status)    status ;;
    *)         echo "usage: $0 home|home-mgmt|away|status" >&2; exit 2 ;;
esac
