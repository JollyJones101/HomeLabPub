#!/bin/bash
# Chunk 02: create the lab VMs as full clones of the Debian 13 cloud-init template (9000).
# VMID 1xx <-> IP 10.27.0.xx. Resources from docs/architecture/resource-budget.md.
set -euo pipefail

TEMPLATE=9000

# clone VMID NAME CORES MEM_MB DISK_GB BOOT_ORDER
clone() {
    local id=$1 name=$2 cores=$3 mem=$4 disk=$5 order=$6
    local ip="10.27.0.$((id - 100))"
    if qm status "$id" >/dev/null 2>&1; then
        echo "VMID $id exists, skipping $name"
        return
    fi
    qm clone "$TEMPLATE" "$id" --name "$name" --full 1 >/dev/null
    qm set "$id" --cores "$cores" --memory "$mem" --balloon 0 \
        --ipconfig0 "ip=${ip}/24,gw=10.27.0.1" \
        --onboot 1 --startup "order=${order}" >/dev/null
    qm disk resize "$id" scsi0 "${disk}G" >/dev/null
    echo "created $name (VMID $id, $ip, ${cores}c/${mem}MB/${disk}G)"
}

clone 120 auth01  2 1536 10 1    # chunk 14 (D-16): Authentik off media01
clone 121 edge01  1 1536 10 1
clone 122 media01 2 4608 28 2    # 5632 until D-16
clone 123 game01  2 3584 12 3
