# ADR-0005 — Shrink the router DHCP pool to free a static block

- Date: 2026-12-05
- Status: **superseded by [ADR-0006](ADR-0006-portable-lab-network.md)**, never implemented

## Context

The home router's DHCP pool covers `192.168.0.2–.254`. The Proxmox host was static on `.231`,
inside the pool, so any static IP on the LAN risks a conflict.

## Proposed decision (not carried out)

Shrink the pool to `.100–.254` and put the host and VMs on static IPs `.20–.29` on the home LAN.

## Why superseded

The laptop must be portable. With the VMs on an internal NAT network (ADR-0006), they no longer
take addresses on the outer LAN. The host uses DHCP (optionally with a router reservation at home),
so the router pool can stay as it is. Kept as a record of the rejected path.
