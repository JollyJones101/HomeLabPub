#!/bin/bash
# Chunk 04: Tailscale policy reachability tests, run from the admin PC (Git Bash).
# Result per probe:
#   open     = TCP connect succeeded (allowed + something listening)
#   refused  = allowed by Tailscale, nothing listening (RST)
#   timeout  = dropped (Tailscale policy or host firewall)
# Usage: scripts/ts-policy-tests.sh [label]
set -u
KEY=${KEY:-/c/Users/Gebruiker/.ssh/pve}
PVE=<ts-pve>; EDGE=<ts-edge01>; MEDIA=<ts-media01>; GAME=<ts-game01>
O="-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

# probe from this PC: uses bash /dev/tcp with a 5 s timeout
probe_pc() {
    local out
    out=$(timeout 5 bash -c "exec 3<>/dev/tcp/$1/$2" 2>&1) && { echo open; return; }
    [[ $out == *"refused"* ]] && echo refused || echo timeout
}
# probe from a lab VM (over its own Tailscale interface)
probe_vm() { # vm_ts_ip target port
    ssh -i "$KEY" $O labadmin@"$1" \
        "out=\$(timeout 5 bash -c 'exec 3<>/dev/tcp/$2/$3' 2>&1) && echo open || { [[ \$out == *refused* ]] && echo refused || echo timeout; }" 2>/dev/null \
        || echo "ssh-failed"
}

row() { printf '%-34s %-22s %-8s %s\n' "$1" "$2" "$3" "$4"; }
echo "=== Tailscale policy tests ${1:-} ($(date '+%F %T'))"
row "probe" "target" "result" "expect (strict policy)"
row "PC (admin) -> edge01:22"   "$EDGE:22"     "$(probe_pc $EDGE 22)"     "open"
row "PC (admin) -> pve:8006"    "$PVE:8006"    "$(probe_pc $PVE 8006)"    "open"
row "PC (admin) -> edge01:80"   "$EDGE:80"     "$(probe_pc $EDGE 80)"     "timeout until chunk 08 (vmfw drops 80), then open"
row "PC (admin) -> media01:8096" "$MEDIA:8096" "$(probe_pc $MEDIA 8096)"  "timeout"
row "PC (admin) -> game01:25565" "$GAME:25565" "$(probe_pc $GAME 25565)"  "timeout (admin not in group:minecraft)"
row "edge01 -> media01:22"      "$MEDIA:22"    "$(probe_vm $EDGE $MEDIA 22)" "timeout (lab-to-lab)"
row "edge01 -> pve:8006"        "$PVE:8006"    "$(probe_vm $EDGE $PVE 8006)" "timeout"
row "game01 -> edge01:22"       "$EDGE:22"     "$(probe_vm $GAME $EDGE 22)"  "timeout"
