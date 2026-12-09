# Resource budget

The assignment's group cap (5 vCPU / 15 GB RAM / 75 GB disk) is kept as a **self-imposed**
budget (D-01). Changes need a short motivation here.

## Laptop (Proxmox host)

| Resource | Physical | Reserved for host | Available for VMs |
|---|---|---|---|
| CPU | Intel i7-10750H, 6 cores / 12 threads (Proxmox shows 12) | — | cap: 5 vCPU |
| RAM | 16 GiB | ≥ 4 GiB (Proxmox + page cache; more if ZFS) | 10.5 GiB allocated, no overcommit |
| Disk | 1 TB **HDD** (spinning) | ≥ 15 GB free | cap: 75 GB for VMs |
| NIC | Ethernet (in use) | — | `vmbr0` |
| Software | Proxmox VE 9.3.1, kernel 7.0.14-31-pve, EFI + Secure Boot | | |

Why the RAM cap matters here: with 16 GiB physical, the assignment's 15 GB "group cap" would leave
the host almost nothing. The real limit is the VM allocation of 10.5 GiB, leaving ~5.5 GiB for the
host. Without ballooning, this means no swapping under load — verified in `PVE-01`.

HDD notes: random I/O is slow, so expect slower VM boots, Authentik/PostgreSQL startup and
Minecraft chunk loading. Mitigations: LVM-thin (no ZFS, D-09), small worlds, low view distance,
and `iothread` + VirtIO SCSI single on the VM disks. The 75 GB cap stays; the large remaining space
may later hold backups or extra media (motivate here first). Motivated: a 300 GB media data disk
(D-11) — media is user data, not lab infrastructure, so it sits outside the cap. Shut the laptop down before moving it:
a spinning disk does not like being carried while running.

## VM allocation

| VM | vCPU | RAM | Disk | Container limits |
|---|---:|---:|---:|---|
| `edge01` | 1 | 1.5 GiB | 10 GB | Traefik, DNS |
| `auth01` | 2 | 1.5 GiB | 10 GB | Authentik server 1.0 / 1 GiB, worker 0.75 / 1 GiB, PostgreSQL 0.5 / 512 MiB, LDAP outpost 0.25 / 128 MiB (moved from `media01` in chunk 14, D-16; idle ≈ 0.7 GiB together) |
| `media01` | 2 | 4.5 GiB | 28 GB | Jellyfin 1.5 CPU / 2 GiB, join 0.25 / 64 MiB, admin app 0.25 / 64 MiB; chunk 14 (D-17): Seerr 0.5 / 512 MiB, Radarr 0.5 / 512 MiB, Sonarr 0.5 / 512 MiB, Prowlarr 0.25 / 384 MiB (raised 2026-12-07 after an OOM kill, DL-04), qBittorrent 0.75 / 512 MiB (idle ≈ 0.45 GiB together). 5.5 GiB until chunk 14 |
| `game01` | 2 | 3.5 GiB | 12 GB | Minecraft ≤ 2.5 GB (heap ≤ 2 GB), map web 0.25 CPU / 64 MiB (cap 256 MB, chunk 12); renderer uNmINeD ≤ 1 vCPU / 1 GB, only while rendering (first render: 7 s, ≈ 220 MiB) |
| **Total** | **7** | **11 GiB** | **60 GB** | (chunk 14: +`auth01`, `media01` −1 GiB) |
| `media01` data disk (`scsi1`) | — | — | 300 GB (thin) | media library + downloads, outside the 75 GB cap (D-11) |

The Oracle VM (`vps01`) is outside this budget (separate cloud resources, see ADR-0004).

## Measurements (`PVE-01`)

| Date | Scenario | Host CPU | Host RAM | Disk used | Notes |
|---|---|---|---|---|---|
| 2026-12-05 | 3 VMs just booted, no apps; load 2.0 (cloud-init upgrades) | 12 threads, 5 vCPU assigned | 4.9 / 15.4 GiB used, swap 0 | `local-lvm` 0.6 % (thin), allocated 53 GB incl. 3 GB template | RAM rises as VMs touch their memory; max ≈ 10.5 GiB VMs + host |
| 2026-12-06 | chunk 14: 4 VMs (`auth01` added, `media01` at 4.5 GiB), download stack idle | 12 threads, 7 vCPU assigned | 9.0 / 15.4 GiB used, 6.7 GiB available right after the `media01` restart | — | `media01` guest 0.74 GiB used; containers: Jellyfin 267 MiB, Seerr 83, Radarr 102, Sonarr 99, Prowlarr 103, qBittorrent 47 MiB |
| | Jellyfin direct play + 1 MC player | | | | |
