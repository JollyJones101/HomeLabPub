# ADR-0004 — Oracle VM (`vps01`) as outside test node, later extensions

- Date: 2026-12-05
- Status: accepted

## Context

An Oracle Cloud ARM (Ampere A1) VM with a public IP is available but not yet set up. It is not part
of the assignment.

## Decision

- OS: latest **Ubuntu LTS Minimal (aarch64)** platform image (Oracle has no official Debian image;
  Ubuntu Minimal is the closest small, well-supported option on Ampere).
- Shape: `VM.Standard.A1.Flex`, 1 OCPU / 6 GB RAM / 50 GB boot volume — plenty, and leaves free-tier
  headroom.
- Role now: **tailnet node `tag:vps` with no access granted** — the "outside internet" client for
  negative tests (SEC-01, MC-02, PRX-02/03 from outside).
- Inbound from the internet: **SSH only**, ideally restricted to your home public IP in the OCI
  security list. Tailscale needs no inbound ports.
- Later (chunk 14+), each needing its own ADR: **public Minecraft entry point** (main goal, D-10),
  off-site backups, uptime monitoring, real public ingress for the join page.

**Update 2026-12-07:** the public Minecraft entry is built (D-10, [oracle/vps01.md §6](../../../oracle/vps01.md)).
`tag:vps` now has exactly one grant, `tag:game:25565`; inbound from the internet is SSH + TCP
25565. The SEC-01 outside test is unchanged (no other lab port). For MC-02 "outside user without
access", `vps01` no longer counts: use a non-group tailnet device or a non-whitelisted account
through the public IP (MC-04).

**Update 2026-12-08:** `vps01` is now also the public web entry and the torrent exit
([ADR-0008](ADR-0008-public-domain-and-vps-gateway.md)): extra grant `tag:vps → tag:edge:8443`;
inbound from the internet adds TCP 80/443, UDP 51820 and TCP/UDP 51413.

## Consequences

- One more machine to patch and offboard; it is in the risk register (R-09, R-11).
- Free-tier "idle" instances can be reclaimed by Oracle; see R-11.
- Setup steps: [oracle/vps01.md](../../../oracle/vps01.md).
