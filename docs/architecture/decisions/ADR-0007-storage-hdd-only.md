# ADR-0007 — All VM storage on the HDD; NVMe untouched

- Date: 2026-12-05
- Status: accepted
- Resolves: D-09

## Context

The laptop has a 1 TB HDD (Proxmox installed, `local-lvm` thin pool of 794 GB) and a 477 GB NVMe
SSD with an existing Windows install. VM disks on the SSD would be much faster.

## Decision

- Everything is built on the HDD: VM disks on `local-lvm` (LVM-thin), ISOs/templates on `local`.
- The NVMe SSD is **not touched**: no storage added, no partitions changed, not passed through.
- Later, the whole HDD may be cloned to a 1 TB SSD the owner already has (same size, so a block
  clone fits). That is a separate change with its own ADR and a backup first.

## Consequences

- Slower VM boots, PostgreSQL/Authentik startup and Minecraft chunk loading (R-17). Mitigations:
  VirtIO SCSI single + `iothread`, `discard=on` on VM disks, small worlds, low view distance.
- LVM-thin, not ZFS: no ARC eating the 16 GB RAM.
- A future clone to SSD changes no configuration: same disk layout, same storage names.
